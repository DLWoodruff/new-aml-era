# julia --project=. uc.jl [--lp] instance.json
#
# Builds the model and passes it to Gurobi, without solving. With --lp it also
# solves the LP relaxation and prints its objective (used only to check the
# model against the C program).

const T_START = time()

using JuMP, Gurobi, Printf
include("uc_data.jl")
include("uc_model.jl")

function main(args)
    lp = "--lp" in args
    path = only(filter(a -> !startswith(a, "--"), args))
    t0 = time()
    inst = read_instance(path)
    t1 = time()
    m = build_model(inst, Gurobi.Optimizer; relax = lp)
    set_silent(m)
    t2 = time()
    MOI.Utilities.attach_optimizer(m)   # copy the model into Gurobi
    t3 = time()
    g = unsafe_backend(m)
    nv, nc, nnz, nb = Ref{Cint}(), Ref{Cint}(), Ref{Cint}(), Ref{Cint}()
    GRBupdatemodel(g)
    GRBgetintattr(g, "NumVars", nv)
    GRBgetintattr(g, "NumConstrs", nc)
    GRBgetintattr(g, "NumNZs", nnz)
    GRBgetintattr(g, "NumBinVars", nb)
    println("size=$(nv[]) vars, $(nb[]) binaries, $(nc[]) constraints, $(nnz[]) nonzeros")
    println("read=$(round(t1 - t0, digits = 2)) build=$(round(t2 - t1, digits = 2)) ",
            "copy=$(round(t3 - t2, digits = 2)) since_start=$(round(t3 - T_START, digits = 2))")
    if lp
        optimize!(m)
        println("status=$(termination_status(m)) objective=$(Printf.@sprintf("%.6f", objective_value(m)))")
    end
end

main(ARGS)
