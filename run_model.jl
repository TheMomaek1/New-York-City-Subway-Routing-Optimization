# Optimizes weekday 8-9 AM subway frequencies and compares them with the
# published timetable. Usage:
#
#   julia --project=. run_model.jl            # free HiGHS solver
#   julia --project=. run_model.jl gurobi     # needs Gurobi.jl and a license
#
# Writes results/summary.csv, results/frequencies.csv and results/scenarios.csv.

using CSV, DataFrames, DataStructures, JuMP, Random

const ROOT = @__DIR__
include(joinpath(ROOT, "src", "network.jl"))
include(joinpath(ROOT, "src", "assignment.jl"))
include(joinpath(ROOT, "src", "milp.jl"))

if "gurobi" in lowercase.(ARGS)
    using Gurobi
    const OPTIMIZER = Gurobi.Optimizer
else
    using HiGHS
    const OPTIMIZER = HiGHS.Optimizer
end

percent_lower(new, old) = old == 0 ? 0.0 : round(100 * (1 - new / old), digits = 2)

function compare(net, settings; start = published(net), trust = 10, log = devnull)
    before = assign(net, published(net); wait_weight = settings.wait_weight)
    tph, after = optimize_timetable(net, OPTIMIZER; settings, start, trust, log)
    cost(a) = disutility(a; wait_weight = settings.wait_weight, crowding_weight = settings.crowding_weight)
    return tph, before, after, percent_lower(cost(after), cost(before))
end

function main()
    net = load_network(ROOT)
    results = mkpath(joinpath(ROOT, "results"))

    println("Base case: same train-minutes as the published timetable")
    tph, before, after, improvement = compare(net, Settings(); log = stdout)
    row(name, get) = (measure = name, published = round(get(before), digits = 3),
                      optimized = round(get(after), digits = 3),
                      percent_lower = percent_lower(get(after), get(before)))
    per_rider(field) = a -> getfield(a, field) / a.riders
    summary = DataFrame([
        row("disutility, minutes per rider", a -> disutility(a) / a.riders),
        row("waiting, minutes per rider", per_rider(:wait)),
        row("riding, minutes per rider", per_rider(:ride)),
        row("walking and changing, minutes per rider", per_rider(:walk)),
        row("crowded minutes per rider", per_rider(:crowding)),
        row("boardings per rider", per_rider(:boardings)),
    ])
    CSV.write(joinpath(results, "summary.csv"), summary)
    println(summary)

    frequencies = DataFrame(route = [l.route for l in net.lines],
                            direction_id = [l.direction for l in net.lines],
                            published_tph = published(net), optimized_tph = Int.(tph))
    frequencies.change = frequencies.optimized_tph .- frequencies.published_tph
    CSV.write(joinpath(results, "frequencies.csv"), frequencies)
    println(frequencies)

    scenarios = DataFrame(scenario = String[], disutility_percent_lower = Float64[],
                          waiting_percent_lower = Float64[], train_minutes_vs_published = Float64[])
    function record(name, settings; options...)
        f, b, a, better = compare(net, settings; options...)
        used = train_minutes(net, f) / train_minutes(net, published(net))
        push!(scenarios, (name, better, percent_lower(a.wait, b.wait), round(used, digits = 4)))
        println(rpad(name, 32), better, "% lower")
    end
    push!(scenarios, ("Base case", improvement, percent_lower(after.wait, before.wait),
                      round(train_minutes(net, tph) / train_minutes(net, published(net)), digits = 4)))
    record("Fractional trains allowed", Settings(integer = false))
    record("Waiting counts double", Settings(wait_weight = 2.0))
    record("Crowding ignored", Settings(crowding_weight = 0.0))
    record("Crowding counts triple", Settings(crowding_weight = 3.0))
    for seed in 1:3
        # A different starting timetable should lead to the same answer.
        rng = MersenneTwister(seed)
        start = [max(1, round(Int, n * (0.6 + 0.8 * rand(rng)))) for n in published(net)]
        record("Random start $seed", Settings(); start, trust = 20)
    end
    for fleet in (0.90, 0.95, 1.05, 1.10)
        record("Train-minutes at $(round(Int, 100fleet))%", Settings(fleet_factor = fleet))
    end
    # The most any timetable could do: a train always waiting on every line.
    limit = assign(net, 1000 .* published(net))
    push!(scenarios, ("Unlimited trains (upper bound)", percent_lower(disutility(limit), disutility(before)),
                      percent_lower(limit.wait, before.wait), Inf))
    CSV.write(joinpath(results, "scenarios.csv"), scenarios)
end

main()
