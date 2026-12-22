# Reads model_inputs/ and holds the network the model runs on.

struct Pattern
    line::Int                 # index into Network.lines
    share::Float64            # fraction of the line's trains that run this pattern
    stops::Vector{Int}        # station indices, in order
    minutes::Vector{Float64}  # scheduled minutes from each stop to the next
end

struct Line
    route::String
    direction::Int
    published::Int            # trains per hour in the published timetable
    run_minutes::Float64      # average end-to-end run time
    capacity::Float64         # riders per train at the MTA loading guideline
end

struct Demand
    destination::Int          # complex index
    origins::Vector{Int}      # complex indices
    riders::Vector{Float64}
end

struct Network
    lines::Vector{Line}
    patterns::Vector{Pattern}
    transfers::Vector{Tuple{Int,Int,Float64}}   # from station, to station, minutes
    complex_stations::Vector{Vector{Int}}
    demand::Vector{Demand}
    station_names::Vector{String}
    change_minutes::Vector{Float64}             # to change trains without leaving the station
end

function load_network(root::AbstractString; od_file = joinpath(root, "model_inputs", "od_8am.csv"))
    input(name) = CSV.read(joinpath(root, "model_inputs", name), DataFrame;
                           types = Dict(:route_id => String, :stop_id => String,
                                        :from_stop_id => String, :to_stop_id => String),
                           validate = false)
    cap = CSV.read(joinpath(root, "datasets", "line_capacity_guideline.csv"), DataFrame;
                   types = Dict(:route_id => String))
    riders_per_train = Dict(r.route_id => Float64(r.cars_per_train * r.guideline_riders_per_car)
                            for r in eachrow(cap))

    lines = [Line(r.route_id, r.direction_id, r.published_tph, r.run_minutes,
                  riders_per_train[r.route_id]) for r in eachrow(input("lines.csv"))]
    line_index = Dict((l.route, l.direction) => i for (i, l) in enumerate(lines))

    stops = input("stops.csv")
    station_index = Dict(id => i for (i, id) in enumerate(stops.stop_id))
    complexes = sort(unique(stops.complex_id))
    complex_index = Dict(id => i for (i, id) in enumerate(complexes))
    complex_stations = [Int[] for _ in complexes]
    for (i, id) in enumerate(stops.complex_id)
        push!(complex_stations[complex_index[id]], i)
    end

    sequence = groupby(input("pattern_stops.csv"), :pattern)
    patterns = map(eachrow(input("patterns.csv"))) do r
        s = sort(DataFrame(sequence[(pattern = r.pattern,)]), :position)
        Pattern(line_index[(r.route_id, r.direction_id)], r.share,
                [station_index[id] for id in s.stop_id],
                Float64.(s.minutes_to_next[1:end-1]))
    end

    transfers = [(station_index[r.from_stop_id], station_index[r.to_stop_id], Float64(r.walk_minutes))
                 for r in eachrow(input("transfers.csv"))]

    od = CSV.read(od_file, DataFrame)
    demand = Demand[]
    for g in groupby(od, :destination_complex_id)
        push!(demand, Demand(complex_index[g.destination_complex_id[1]],
                             [complex_index[o] for o in g.origin_complex_id], Float64.(g.riders)))
    end
    return Network(lines, patterns, transfers, complex_stations, demand, String.(stops.name),
                   Float64.(stops.change_minutes))
end

published(net::Network) = [l.published for l in net.lines]
