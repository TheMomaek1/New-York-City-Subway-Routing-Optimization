# The mixed-integer linear program that sets trains per hour on every line.
#
# Riders' routes come from an Assignment. With those routes fixed, waiting time
# for a set of trains is 30 / F minutes, which is convex in the combined
# frequency F, so tangent lines describe it with linear constraints. Solving the
# MILP moves riders to new routes, so optimize_timetable() alternates the two and
# keeps a timetable only if disutility falls once every rider is reassigned.

Base.@kwdef struct Settings
    fleet_factor::Float64 = 1.0         # train-minutes allowed, relative to the published timetable
    policy_headway::Float64 = 10.0      # longest peak headway allowed, in minutes
    track_limit::Float64 = 30.0         # trains per hour on one track, unless more are published
    wait_weight::Float64 = 1.0
    crowding_weight::Float64 = 1.0
    integer::Bool = true
end

"Minutes a train is tied up per one-way trip: the run plus a turnaround of 10%, at least 4 minutes."
trip_minutes(l::Line) = l.run_minutes + max(4.0, 0.1 * l.run_minutes)

train_minutes(net, tph) = sum(f * trip_minutes(l) for (f, l) in zip(tph, net.lines))

"Lines that share trains, so that expresses can return as locals: F and FX, 6 and 6X, 7 and 7X, J and Z."
line_family(route) = route == "Z" ? "J" : String(rstrip(route, 'X'))

"Consecutive station pairs, with the share of each line's trains that run between them."
function track_segments(net)
    segments = Dict{Tuple{Int,Int},Dict{Int,Float64}}()
    for p in net.patterns, k in eachindex(p.minutes)
        shares = get!(segments, (p.stops[k], p.stops[k+1]), Dict{Int,Float64}())
        shares[p.line] = get(shares, p.line, 0.0) + p.share
    end
    return collect(values(segments))
end

function build_milp(net, current, a::Assignment, trust, s::Settings, optimizer)
    pub = published(net)
    L = eachindex(net.lines)
    model = Model(optimizer)
    set_silent(model)
    set_optimizer_attribute(model, MOI.RelativeGapTolerance(), 1e-6)

    # Trains per hour. No line may fall below its published service or one train
    # every `policy_headway` minutes, whichever is less.
    lowest = [min(pub[l], 60 / s.policy_headway) for l in L]
    @variable(model, max(lowest[l], current[l] - trust) <= f[l in L] <= current[l] + trust, integer = s.integer)

    # Fleet: no more train-minutes than the published timetable uses.
    @constraint(model, train_minutes(net, f) <= s.fleet_factor * train_minutes(net, pub))

    # Track capacity between each pair of consecutive stops.
    for shares in track_segments(net)
        limit = max(s.track_limit, sum(share * pub[l] for (l, share) in shares))
        @constraint(model, sum(share * f[l] for (l, share) in shares) <= limit)
    end

    # Trains that go one way must come back: no family of lines may become more
    # lopsided between directions than it is today.
    sign(l) = net.lines[l].direction == 0 ? 1 : -1
    for family in unique(line_family(l.route) for l in net.lines)
        members = [l for l in L if line_family(net.lines[l].route) == family]
        today = abs(sum(sign(l) * pub[l] for l in members))
        @constraint(model, -today <= sum(sign(l) * f[l] for l in members) <= today)
    end

    # Waiting time.
    sets = collect(a.waiting)
    @variable(model, wait[eachindex(sets)] >= 0)
    for (i, (patterns, _)) in enumerate(sets)
        total = @expression(model, sum(net.patterns[p].share * f[net.patterns[p].line] for p in patterns))
        now = sum(net.patterns[p].share * current[net.patterns[p].line] for p in patterns)
        for ratio in (0.5, 0.65, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 2.0)
            F = now * ratio
            @constraint(model, wait[i] >= 30 / F - 30 / F^2 * (total - F))
        end
    end

    # Riders above the loading guideline.
    crowding = AffExpr(0.0)
    for (p, pat) in enumerate(net.patterns), k in eachindex(pat.minutes)
        a.loads[p][k] > 0 || continue
        over = @variable(model, lower_bound = 0)
        room = net.lines[pat.line].capacity * pat.share
        @constraint(model, over >= a.loads[p][k] - room * f[pat.line])
        add_to_expression!(crowding, pat.minutes[k], over)
    end

    @objective(model, Min,
        s.wait_weight * sum(riders * wait[i] for (i, (_, riders)) in enumerate(sets)) +
        s.crowding_weight * crowding -
        sum(a.split_gradient[l] * (f[l] - current[l]) for l in L))
    return model, f
end

"""
Alternate the MILP and the rider assignment until no step lowers disutility.
`trust` limits how many trains per hour each line may change in one step.
"""
function optimize_timetable(net, optimizer; settings = Settings(), start = published(net),
                            trust = 10, log = stdout)
    graph = Graph(net)
    cost(a) = disutility(a; wait_weight = settings.wait_weight, crowding_weight = settings.crowding_weight)
    evaluate(f) = assign(net, f; graph, wait_weight = settings.wait_weight)
    current = Float64.(start)
    a = evaluate(current)
    println(log, "start            disutility ", round(cost(a) / a.riders, digits = 4), " min per rider")
    # A start that breaks the constraints is replaced by the first solution, better or not.
    must_move = start != published(net) || settings.fleet_factor < 1
    for step in 1:60
        model, f = build_milp(net, current, a, trust, settings, optimizer)
        optimize!(model)
        is_solved_and_feasible(model) || error("MILP not solved: $(termination_status(model))")
        next = settings.integer ? round.(value.(f)) : value.(f)
        b = next == current ? a : evaluate(next)
        if (must_move && step == 1) || cost(b) < cost(a) - 1e-6 * cost(a)
            current, a = next, b
            println(log, "step $step, trust $trust  disutility ", round(cost(a) / a.riders, digits = 4))
        elseif trust > 1
            trust = trust ÷ 2
        else
            break
        end
    end
    return current, a
end
