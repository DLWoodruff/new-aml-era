# julia --project=. timing_warm.jl instance.json
#
# Warm-session timing: build the base model once, as a user would before making
# the change, then time re-including the edited model file and rebuilding
# (through the copy into Gurobi, with no solve) after adding (70) and again after
# removing it.

using JuMP, Gurobi
include("uc_data.jl")

const GRB_ENV = Gurobi.Env()

function rebuild(file, inst)
    t0 = time()
    include(file)
    m = Base.invokelatest(build_model, inst, () -> Gurobi.Optimizer(GRB_ENV))
    set_silent(m)
    MOI.Utilities.attach_optimizer(m)
    nc = num_constraints(m; count_variable_in_set_constraints = false)
    return time() - t0, nc
end

inst = read_instance(only(ARGS))
for (label, file) in [("initial", "variants/uc_model_base.jl"),
                      ("add", "variants/uc_model_added.jl"),
                      ("remove", "variants/uc_model_base.jl")]
    dt, nc = rebuild(file, inst)
    println("$label: $(round(dt, digits = 2)) s ($nc constraints)")
end
