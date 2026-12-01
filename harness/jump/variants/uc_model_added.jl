# Formulation T of Knueven, Ostrowski, and Watson in JuMP. Equation numbers are
# those of formulation.tex. The model is the C program's default model,
# including the departures recorded in its NOTES.md.

using JuMP

const C_LP = 10000.0
const C_RP = 1000.0

pos(x) = max(x, 0.0)

function build_model(inst::Instance, optimizer; relax = false)
    T, gens = inst.T, inst.gens
    G = eachindex(gens)
    m = Model(optimizer)

    @variable(m, u[g in G, t in 1:T], Bin)
    @variable(m, v[g in G, t in 1:T], Bin)
    @variable(m, w[g in G, t in 1:T], Bin)
    @variable(m, pp[g in G, t in 1:T] >= 0)      # p'
    @variable(m, pa[g in G, t in 1:T] >= 0)      # pbar'
    @variable(m, pl[g in G, l in 1:nseg(gens[g]), t in 1:T] >= 0)
    @variable(m, inst.ren_min[t] <= pW[t in 1:T] <= inst.ren_max[t])   # (63)
    @variable(m, splus[t in 1:T] >= 0)
    @variable(m, sminus[t in 1:T] >= 0)
    @variable(m, sR[t in 1:T] >= 0)

    # (3) as bounds on u, and must-run units.
    for g in G, t in 1:T
        gen = gens[g]
        (t <= gen.need_up || gen.must_run) && set_lower_bound(u[g, t], 1)
        t <= gen.need_down && set_upper_bound(u[g, t], 0)
    end

    # v and w for any period: historical data before the horizon, 0 after it.
    V(g, t) = t > T ? 0.0 : t >= 1 ? 1.0 * v[g, t] : float(hist_v(gens[g], t))
    W(g, t) = t > T ? 0.0 : t >= 1 ? 1.0 * w[g, t] : float(hist_w(gens[g], t))
    U(g, t) = t >= 1 ? 1.0 * u[g, t] : float(gens[g].on0)
    PP(g, t) = t >= 1 ? 1.0 * pp[g, t] :
               gens[g].on0 == 1 ? gens[g].p0 - gens[g].pmin : 0.0

    obj = AffExpr(0.0)
    for g in G
        gen = gens[g]
        ut, dt, R = gen.ut, gen.dt, gen.pmax - gen.pmin
        P(l) = gen.pw[l+1]

        for t in 1:T
            # (2)
            @constraint(m, U(g, t) - U(g, t - 1) == V(g, t) - W(g, t))
        end
        # (4), (5): from min(UT,T) and min(DT,T) (NOTES.md, departure 2).
        for t in min(ut, T):T
            @constraint(m, sum(V(g, i) for i in t-ut+1:t) <= u[g, t])
        end
        for t in min(dt, T):T
            @constraint(m, sum(W(g, i) for i in t-dt+1:t) <= 1 - u[g, t])
        end

        for t in 1:T
            # (17)
            @constraint(m, pp[g, t] <= pa[g, t])
            if ut == 1
                # (23a), (23b)
                @constraint(m, pa[g, t] <= R * u[g, t] - (gen.pmax - gen.su) * V(g, t) -
                                           pos(gen.su - gen.sd) * W(g, t + 1))
                @constraint(m, pa[g, t] <= R * u[g, t] - (gen.pmax - gen.sd) * W(g, t + 1) -
                                           pos(gen.sd - gen.su) * V(g, t))
            end
            # (38)
            @constraint(m, pa[g, t] <= R * u[g, t] - (gen.pmax - gen.sd) * W(g, t + 1) -
                sum((gen.pmax - gen.su - i * gen.ru) * V(g, t - i)
                    for i in 0:min(ut - 2, gen.tru); init = 0.0))
            # (40)
            if gen.tru > ut - 2
                @constraint(m, pa[g, t] <= R * u[g, t] -
                    sum((gen.pmax - gen.su - i * gen.ru) * V(g, t - i)
                        for i in 0:min(ut - 1, gen.tru)))
            end
            # (41), with K^SU read with [K^SD]^+ and the corrected extra term
            # (NOTES.md, departures 3 and 4).
            ksd = min(gen.trd, ut - 1, T - t - 1)
            if ksd > 0
                ksu = min(gen.tru, ut - 2 - ksd, t - 1)
                tail = ksu < gen.tru ?
                    pos(gen.sd + ksd * gen.rd - (gen.su + (ksu + 1) * gen.ru)) * V(g, t - ksu - 1) : 0.0
                @constraint(m, pp[g, t] <= R * u[g, t] -
                    sum((gen.pmax - gen.sd - i * gen.rd) * W(g, t + 1 + i) for i in 0:ksd) -
                    sum((gen.pmax - gen.su - i * gen.ru) * V(g, t - i) for i in 0:ksu; init = 0.0) -
                    tail)
            end

            # (35), (36)
            @constraint(m, pa[g, t] - PP(g, t - 1) <=
                           (gen.su - gen.pmin - gen.ru) * v[g, t] + gen.ru * u[g, t])
            @constraint(m, PP(g, t - 1) - pp[g, t] <=
                           (gen.sd - gen.pmin - gen.rd) * w[g, t] + gen.rd * U(g, t - 1))

            # (43); (44) is substituted into the objective.
            @constraint(m, sum(pl[g, l, t] for l in 1:nseg(gen)) == pp[g, t])
            for l in 1:nseg(gen)
                d = P(l) - P(l - 1)
                cv = P(l) <= gen.su ? 0.0 : P(l - 1) < gen.su ? P(l) - gen.su : d
                cw = P(l) <= gen.sd ? 0.0 : P(l - 1) < gen.sd ? P(l) - gen.sd : d
                if ut > 1
                    # (46)
                    @constraint(m, pl[g, l, t] <= d * u[g, t] - cv * V(g, t) - cw * W(g, t + 1))
                else
                    # (48), with the operands of [.]^+ as in (23) (NOTES.md, departure 5).
                    @constraint(m, pl[g, l, t] <= d * u[g, t] - cv * V(g, t) - pos(cw - cv) * W(g, t + 1))
                    @constraint(m, pl[g, l, t] <= d * u[g, t] - cw * W(g, t + 1) - pos(cv - cw) * V(g, t))
                end
                add_to_expression!(obj, gen.slope[l], pl[g, l, t])
            end
            add_to_expression!(obj, gen.cr, u[g, t])
            add_to_expression!(obj, gen.scost[end], v[g, t])
        end

        # (59)-(61): x(t',t) for DT <= t-t' <= TC-1, with t' in the horizon or at
        # the historical shut-down.
        S = length(gen.scost)
        if S >= 2 && gen.tc > dt
            arcs = [(tp, t) for t in 1:T for tp in t-gen.tc+1:t-dt if tp >= 1 || hist_w(gen, tp)]
            x = Dict(a => @variable(m, binary = true) for a in arcs)
            for (tp, t) in arcs
                s = findlast(<=(t - tp), gen.lag)
                add_to_expression!(obj, -(gen.scost[end] - gen.scost[s]), x[(tp, t)])
            end
            for t in 1:T
                into = [a for a in arcs if a[2] == t]
                isempty(into) || @constraint(m, sum(x[a] for a in into) <= v[g, t])     # (59)
            end
            for tp in 1:T
                out = [a for a in arcs if a[1] == tp]
                isempty(out) || @constraint(m, sum(x[a] for a in out) <= w[g, tp])      # (60)
            end
            hist = [a for a in arcs if a[1] < 1]
            isempty(hist) || @constraint(m, sum(x[a] for a in hist) <= 1)               # (60), historical
        end
    end

    for t in 1:T
        # (65) with one bus, and (66)
        @constraint(m, sum(pp[g, t] + gens[g].pmin * u[g, t] for g in G) + pW[t] +
                       splus[t] - sminus[t] == inst.demand[t])
        # (67), with the renewable term (NOTES.md, departure 1)
        @constraint(m, sum(pa[g, t] + gens[g].pmin * u[g, t] for g in G) + pW[t] + sR[t] >=
                       inst.demand[t] + inst.reserve[t])
        # (70) start-up limit
        @constraint(m, sum(v[g, t] for g in G) <= 3)
        add_to_expression!(obj, C_LP, splus[t])
        add_to_expression!(obj, C_LP, sminus[t])
        add_to_expression!(obj, C_RP, sR[t])
    end

    @objective(m, Min, obj)
    relax && relax_integrality(m)
    return m
end
