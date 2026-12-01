# Instance reading and preprocessing for the JuMP model of formulation T.
# This mirrors src/instance.c of the C program; NOTES.md of that program
# explains each preprocessing step.

using JSON

const MW_TOL = 1e-9

struct Gen
    name::String
    must_run::Bool
    pmin::Float64
    pmax::Float64
    ru::Float64
    rd::Float64
    su::Float64            # clipped to pmax
    sd::Float64            # clipped to pmax
    ut::Int
    dt::Int
    on0::Int
    up0::Int
    down0::Int
    p0::Float64
    lag::Vector{Int}       # T^s, s = 1..S, with lag[1] = DT
    scost::Vector{Float64} # C^s
    tc::Int                # TC = lag[S]
    pw::Vector{Float64}    # pw[l+1] = Pbar^l, l = 0..L
    slope::Vector{Float64} # slope[l] = C^l, l = 1..L
    cr::Float64            # C^R
    tru::Int
    trd::Int
    need_up::Int           # U of (3a)
    need_down::Int         # D of (3b)
end

struct Instance
    T::Int
    demand::Vector{Float64}
    reserve::Vector{Float64}
    ren_min::Vector{Float64}
    ren_max::Vector{Float64}
    gens::Vector{Gen}
end

nseg(g::Gen) = length(g.slope)
hist_v(g::Gen, tau) = g.on0 == 1 && g.up0 > 0 && tau == 1 - g.up0
hist_w(g::Gen, tau) = g.on0 == 0 && g.down0 > 0 && tau == 1 - g.down0

floor_ratio(num, den) = floor(Int, num / den + 1e-9)

function curve_value(mw, cost, x)
    n = length(mw)
    n == 1 && return cost[1]
    k = 1
    while k < n - 1 && x > mw[k+1]
        k += 1
    end
    d = mw[k+1] - mw[k]
    d <= 0 && return cost[k]
    return cost[k] + (cost[k+1] - cost[k]) * (x - mw[k]) / d
end

function read_gen(name, d)
    geti(k) = round(Int, d[k])
    pmin, pmax = Float64(d["power_output_minimum"]), Float64(d["power_output_maximum"])
    ru, rd = Float64(d["ramp_up_limit"]), Float64(d["ramp_down_limit"])
    su = min(Float64(d["ramp_startup_limit"]), pmax)
    sd = min(Float64(d["ramp_shutdown_limit"]), pmax)
    ut, dt = max(geti("time_up_minimum"), 1), max(geti("time_down_minimum"), 1)
    on0, up0, down0 = geti("unit_on_t0"), geti("time_up_t0"), geti("time_down_t0")

    # Start-up categories: T^1 = DT; categories wholly below DT are dropped.
    lags = [round(Int, s["lag"]) for s in d["startup"]]
    costs = [Float64(s["cost"]) for s in d["startup"]]
    first = something(findlast(<=(dt), lags), 1)
    lag, scost = lags[first:end], costs[first:end]
    lag[1] = dt

    # Cost curve restricted to [pmin, pmax], with repeated points removed.
    mw = [Float64(p["mw"]) for p in d["piecewise_production"]]
    cost = [Float64(p["cost"]) for p in d["piecewise_production"]]
    cr = curve_value(mw, cost, pmin)
    pw, slope, last_cost = [pmin], Float64[], cr
    for k in eachindex(mw)
        mw[k] <= pw[end] + MW_TOL && continue
        mw[k] >= pmax - MW_TOL && break
        push!(slope, (cost[k] - last_cost) / (mw[k] - pw[end]))
        push!(pw, mw[k])
        last_cost = cost[k]
    end
    if pmax > pw[end] + MW_TOL
        push!(slope, (curve_value(mw, cost, pmax) - last_cost) / (pmax - pw[end]))
        push!(pw, pmax)
    end

    return Gen(name, geti("must_run") == 1, pmin, pmax, ru, rd, su, sd, ut, dt,
               on0, up0, down0, Float64(d["power_output_t0"]), lag, scost, lag[end],
               pw, slope, cr, floor_ratio(pmax - su, ru), floor_ratio(pmax - sd, rd),
               on0 == 1 && ut > up0 ? ut - up0 : 0,
               on0 == 0 && dt > down0 ? dt - down0 : 0)
end

function read_instance(path)
    d = JSON.parsefile(path)
    T = round(Int, d["time_periods"])
    ren_min, ren_max = zeros(T), zeros(T)
    for (_, r) in d["renewable_generators"]
        ren_min .+= r["power_output_minimum"]
        ren_max .+= r["power_output_maximum"]
    end
    gens = [read_gen(String(k), v) for (k, v) in d["thermal_generators"]]
    return Instance(T, Float64.(d["demand"]), Float64.(d["reserves"]), ren_min, ren_max, gens)
end
