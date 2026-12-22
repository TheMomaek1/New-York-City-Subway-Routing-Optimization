# Assigns every rider to the network for a given timetable.
#
# Riders use "optimal strategies" (Spiess and Florian, 1989): at each platform
# they board whichever useful train comes first, and they pick the set of useful
# trains that minimizes expected minutes. Trains are evenly spaced, so waiting
# for services with a combined frequency of F trains per hour takes 30 / F
# minutes on average.

struct Assignment
    ride::Float64             # rider-minutes on trains
    walk::Float64             # rider-minutes walking between stations
    wait::Float64             # rider-minutes on platforms
    crowding::Float64         # rider-minutes ridden above the loading guideline
    riders::Float64
    boardings::Float64
    loads::Vector{Vector{Float64}}            # riders on each pattern after each stop
    waiting::Dict{Vector{Int},Float64}        # riders waiting for each set of patterns
    split_gradient::Vector{Float64}           # rider-minutes saved per extra train, by
                                              # shifting riders to the better trains in a set
end

"Rider-minutes the timetable costs. `crowding_weight` is the extra minutes felt per crowded minute."
disutility(a::Assignment; wait_weight = 1.0, crowding_weight = 1.0) =
    a.ride + a.walk + wait_weight * a.wait + crowding_weight * a.crowding

struct Graph
    n_stations::Int
    offset::Vector{Int}                                # node of a pattern's stop k is offset + k
    board::Vector{Vector{Int}}                         # patterns' nodes boardable at a station
    walk_into::Vector{Vector{Tuple{Int,Float64}}}
    node_pattern::Vector{Int}
    node_position::Vector{Int}
    node_station::Vector{Int}
end

function Graph(net::Network)
    n = sum(length, net.complex_stations)
    offset, node_pattern, node_position, node_station = Int[], zeros(Int, n), zeros(Int, n), collect(1:n)
    board = [Int[] for _ in 1:n]
    for (p, pat) in enumerate(net.patterns)
        push!(offset, length(node_pattern))
        for (k, s) in enumerate(pat.stops)
            push!(node_pattern, p); push!(node_position, k); push!(node_station, s)
            k < length(pat.stops) && push!(board[s], length(node_pattern))
        end
    end
    walk_into = [Tuple{Int,Float64}[] for _ in 1:n]
    for (a, b, m) in net.transfers
        push!(walk_into[b], (a, m))
    end
    return Graph(n, offset, board, walk_into, node_pattern, node_position, node_station)
end

function assign(net::Network, tph::AbstractVector{<:Real}; graph = Graph(net), wait_weight = 1.0)
    N = length(graph.node_pattern)
    freq = [tph[p.line] * p.share for p in net.patterns]
    alight_nodes = [Int[] for _ in 1:graph.n_stations]
    for v in graph.n_stations+1:N
        graph.node_position[v] > 1 && push!(alight_nodes[graph.node_station[v]], v)
    end

    loads = [zeros(length(p.minutes)) for p in net.patterns]
    waiting = Dict{Vector{Int},Float64}()
    split_gradient = zeros(length(net.lines))
    ride = walk = wait = riders = boardings = 0.0

    cost, F, vol = fill(Inf, N), zeros(N), zeros(N)
    next = zeros(Int, N)          # chosen successor, or 0 when the rider waits / has arrived
    walk_time = zeros(N)
    settled, order = falses(N), Int[]
    useful = [Int[] for _ in 1:graph.n_stations]
    heap = BinaryMinHeap{Tuple{Float64,Int}}()

    for d in net.demand
        fill!(cost, Inf); fill!(F, 0.0); fill!(vol, 0.0); fill!(next, 0); fill!(settled, false)
        foreach(empty!, useful); empty!(order)
        for s in net.complex_stations[d.destination]
            cost[s] = 0.0
            push!(heap, (0.0, s))
        end
        relax(i, c, j) = if c < cost[i] - 1e-12
            cost[i] = c; next[i] = j
            push!(heap, (c, i))
            true
        else
            false
        end
        while !isempty(heap)
            c, v = pop!(heap)
            (settled[v] || c > cost[v]) && continue
            settled[v] = true
            push!(order, v)
            if v <= graph.n_stations
                # Riders who arrive or walk on pay nothing extra to get off; changing trains does.
                change = next[v] == 0 && c > 0 ? net.change_minutes[v] : 0.0
                for u in alight_nodes[v]
                    settled[u] || relax(u, c + change, v)
                end
                for (u, m) in graph.walk_into[v]
                    if !settled[u] && relax(u, c + m, v)
                        walk_time[u] = m
                        F[u] = 0.0; empty!(useful[u])
                    end
                end
            else
                p, k = graph.node_pattern[v], graph.node_position[v]
                if k > 1 && !settled[v-1]
                    relax(v - 1, c + net.patterns[p].minutes[k-1], v)
                end
                s = graph.node_station[v]
                if k <= length(net.patterns[p].minutes) && !settled[s] && c < cost[s] - 1e-12 && freq[p] > 0
                    f = freq[p]
                    if F[s] == 0.0
                        new = c + wait_weight * 30 / f
                        if new < cost[s]
                            cost[s] = new; F[s] = f; next[s] = 0
                            push!(useful[s], v); push!(heap, (new, s))
                        end
                    else
                        cost[s] = (F[s] * cost[s] + f * c) / (F[s] + f)
                        F[s] += f
                        push!(useful[s], v); push!(heap, (cost[s], s))
                    end
                end
            end
        end

        for (o, r) in zip(d.origins, d.riders)
            s = argmin(i -> cost[i], net.complex_stations[o])
            isfinite(cost[s]) || error("No route between complexes $o and $(d.destination)")
            vol[s] += r
            riders += r
        end

        for v in Iterators.reverse(order)
            x = vol[v]
            (x == 0.0 || (v <= graph.n_stations && cost[v] == 0.0)) && continue
            if v <= graph.n_stations && next[v] == 0
                wait += x * 30 / F[v]
                boardings += x
                key = sort!([graph.node_pattern[u] for u in useful[v]])
                waiting[key] = get(waiting, key, 0.0) + x
                mean_cost = sum(freq[graph.node_pattern[u]] * cost[u] for u in useful[v]) / F[v]
                for u in useful[v]
                    pat = net.patterns[graph.node_pattern[u]]
                    vol[u] += x * freq[graph.node_pattern[u]] / F[v]
                    split_gradient[pat.line] += x * pat.share * (mean_cost - cost[u]) / F[v]
                end
            else
                w = next[v]
                vol[w] += x
                if v <= graph.n_stations
                    walk += x * walk_time[v]
                elseif w <= graph.n_stations
                    walk += x * (cost[v] - cost[w])
                else
                    p, k = graph.node_pattern[v], graph.node_position[v]
                    loads[p][k] += x
                    ride += x * net.patterns[p].minutes[k]
                end
            end
        end
    end

    crowding = 0.0
    for (p, pat) in enumerate(net.patterns), k in eachindex(pat.minutes)
        room = freq[p] * net.lines[pat.line].capacity
        crowding += max(0.0, loads[p][k] - room) * pat.minutes[k]
    end
    return Assignment(ride, walk, wait, crowding, riders, boardings, loads, waiting, split_gradient)
end
