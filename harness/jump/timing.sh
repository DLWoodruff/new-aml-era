#!/bin/bash
# Times rebuilding the JuMP model after adding (70) and after removing it.
# Fresh process: wall clock of `julia uc.jl` with the edited uc_model.jl.
# Warm session: timing_warm.jl.  No solves are run.
set -e
cd "$(dirname "$0")"
export PATH=$HOME/.juliaup/bin:$PATH
export GUROBI_HOME="${GUROBI_HOME:?set GUROBI_HOME to your Gurobi linux64 directory}"
REPS=${REPS:-5}
DATA=${DATA:-../../data}
out=results/timing_$(date +%Y%m%d-%H%M%S).txt
mkdir -p results
{
    echo "julia $(julia --version | cut -d' ' -f3); $(julia --project=. -e 'using Pkg; Pkg.status()' | tail -n +2 | tr -s ' ' | tr '\n' ';')"
    echo "$(lscpu | grep 'Model name' | tr -s ' ')"
    for inst in rts_gmlc_2020-07-06 ferc_2015-04-01_lw; do
        echo "== $inst, fresh process"
        for rep in $(seq "$REPS"); do
            for step in added base; do
                cp variants/uc_model_$step.jl uc_model.jl
                label=$([ $step = added ] && echo add || echo remove)
                s=$(date +%s.%N)
                julia --project=. uc.jl $DATA/$inst.json > /dev/null 2>&1
                e=$(date +%s.%N)
                printf "rep %d %s: %.2f s\n" "$rep" "$label" "$(echo "$e - $s" | bc)"
            done
        done
        echo "== $inst, warm session"
        for rep in $(seq "$REPS"); do
            echo "rep $rep"
            julia --project=. timing_warm.jl $DATA/$inst.json 2>&1 | grep -E '^(initial|add|remove)'
        done
    done
} | tee "$out"
cp variants/uc_model_base.jl uc_model.jl
