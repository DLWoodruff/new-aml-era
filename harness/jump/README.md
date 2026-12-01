# The model change in JuMP (Appendix C of the note)

A JuMP version of formulation (T), written by Claude Code (2.1.333, Claude Opus 5.5)
on 2026-11-30 from the C program in `../../program/src`, so that both implement the
same model, including the departures in `../../program/NOTES.md`.

- `uc_data.jl`: reads an instance and preprocesses it as `program/src/instance.c` does.
- `uc_model.jl`: the model (the base variant; `timing.sh` overwrites it with each variant).
- `variants/uc_model_base.jl`, `variants/uc_model_added.jl`: without and with the
  start-up limit, which is two lines.
- `uc.jl`: builds the model for one instance and passes it to Gurobi, with no solve.
- `timing_warm.jl`, `timing.sh`: the timing runs. `results/` holds the output reported in the note.

## Check against the C program

    julia --project=. uc.jl --lp ../../data/NAME.json

On all seven instances this gives the same numbers of variables, binaries, constraints
and nonzeros as `program/RESULTS.md`, and the same LP objectives to six decimals.

## Timing

    export GUROBI_HOME=/path/to/gurobi/linux64
    julia --project=. -e 'using Pkg; Pkg.instantiate()'
    ./timing.sh

A rebuild loads the edited model file, builds the model for one instance, and copies
it into Gurobi, with no solve. `timing.sh` measures two scenarios:
- warm session (`timing_warm.jl`, reported in the note): re-`include` the edited file
  in a session that has already built the base model;
- fresh process: wall clock of `julia uc.jl`, which also includes Julia start-up and
  compilation (about 5.9 s on RTS-GMLC and 9.3 s on FERC; not reported in the note).

Run as reported, on the machine described in the note: Julia 1.13.4, JuMP 1.32.1,
Gurobi.jl 1.9.3, Gurobi 13.0.2. Each scenario was repeated five times.
