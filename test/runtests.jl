# julia --project=. test/runtests.jl
using CSV, DataFrames, DataStructures, HiGHS, JuMP, Test

const ROOT = dirname(@__DIR__)
include(joinpath(ROOT, "src", "network.jl"))
include(joinpath(ROOT, "src", "assignment.jl"))
include(joinpath(ROOT, "src", "milp.jl"))

# Stations 1-2-3. A local (6 tph) stops at all three, an express (12 tph) skips 2 and takes 9 minutes instead of 10.
function toy(; local_minutes = [5.0, 5.0], express_minutes = [9.0], riders = 100.0, capacity = 1000.0)
    lines = [Line("L", 0, 6, 10.0, capacity), Line("E", 0, 12, 6.0, capacity)]
    patterns = [Pattern(1, 1.0, [1, 2, 3], local_minutes), Pattern(2, 1.0, [1, 3], express_minutes)]
    Network(lines, patterns, [], [[1], [2], [3]], [Demand(3, [1], [riders])],
            ["A", "B", "C"], [3.0, 3.0, 3.0])
end

@testset "riders board whichever useful train comes first" begin
    a = assign(toy(), [6, 12])
    @test a.wait ≈ 100 * 30 / 18
    @test a.ride ≈ 100 * (6 * 10 + 12 * 9) / 18
    @test a.loads[1] ≈ [100 / 3, 100 / 3]
end

@testset "a slow train is skipped when waiting is faster" begin
    a = assign(toy(local_minutes = [20.0, 20.0]), [6, 12])
    @test a.wait ≈ 100 * 30 / 12
    @test a.ride ≈ 900
    @test sum(a.loads[1]) == 0
end

@testset "crowding counts riders above capacity" begin
    a = assign(toy(local_minutes = [20.0, 20.0], capacity = 5.0), [6, 12])
    @test a.crowding ≈ (100 - 60) * 9
end

@testset "changing trains costs the station's change time" begin
    lines = [Line("X", 0, 10, 4.0, 1000.0), Line("Y", 0, 10, 4.0, 1000.0)]
    patterns = [Pattern(1, 1.0, [1, 2], [4.0]), Pattern(2, 1.0, [2, 3], [4.0])]
    net = Network(lines, patterns, [], [[1], [2], [3]], [Demand(3, [1], [10.0])], ["A", "B", "C"], [3.0, 3.0, 3.0])
    a = assign(net, [10, 10])
    @test (a.ride, a.wait, a.walk) == (80.0, 60.0, 30.0)
    @test a.boardings == 20
end

@testset "real network" begin
    net = load_network(ROOT)
    before = assign(net, published(net))
    @test before.riders ≈ sum(sum(d.riders) for d in net.demand)
    tph, after = optimize_timetable(net, HiGHS.Optimizer; log = devnull)
    @test disutility(after) < disutility(before)
    @test all(isinteger, tph)
    @test train_minutes(net, tph) <= train_minutes(net, published(net)) + 1e-6
    @test all(tph .>= min.(published(net), 6))
    for shares in track_segments(net)
        limit = max(30, sum(s * published(net)[l] for (l, s) in shares))
        @test sum(s * tph[l] for (l, s) in shares) <= limit + 1e-6
    end
end
