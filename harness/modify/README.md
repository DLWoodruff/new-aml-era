# Timing a change to the model

This measures how long Claude Code takes to change the C program after a change to the
formulation's LaTeX, with the formulation and program already in its context. It is the
experiment behind the modification times in the note's Discussion.

One session runs in three steps, each timed by wall clock. The session is saved between
steps and resumed, so it keeps its context. Nothing is asked of a person during the run.

0. **Context.** A fresh session reads `formulation.tex` (Appendix A of the note, as a
   standalone file: `formulation_base.tex`), `NOTES.md`, and the source, and builds the
   program. It changes nothing and runs no solves. Prompt: `LOAD.md`.
1. **Add.** The harness replaces `formulation.tex` with `formulation_added.tex`, which adds
   (70), `sum_g v_g(t) <= N^SU` with `N^SU = 3`, a limit on start-ups per period. The resumed
   session updates the program and `NOTES.md` and recompiles. It runs no solves. Prompt:
   `CHANGE.md`, which says only that `formulation.tex` has been edited.
2. **Remove.** The harness restores `formulation_base.tex`, and the resumed session gets the
   same prompt as in step 1.

After each step, and outside the timed steps, `verify.py` solves the three RTS-GMLC MIPs
with the session's program and reports each objective and the largest number of start-ups in
one period. The harness also diffs the source against the original.

The isolation, permissions, model (`claude-opus-5-5`), and effort (high) are those of
`../session.sh` and `../sandbox.sh`. The differences are that the session is persisted for
resuming, and the working copy holds `../../program`, `../../data`, and `formulation.tex`
rather than the paper.

## Running it

    export GUROBI_ROOT=/path/to/gurobi1302
    ./run.sh

Records go to `runs/<timestamp>/`, with `step0_context/`, `step1_add/`, and `step2_remove/`.
Each holds the same files as a session directory of the main experiment (`timing.txt`,
`summary.txt`, `events.jsonl`, and so on) plus `verification/`. The run directory also has
the source and `NOTES.md` after each step, and the diffs.

`as_run/` holds the scripts exactly as run, with this machine's paths; the scripts here are
the same with the paths made into settings.

## The reported run: `runs/20261130-153008`

Claude Code 2.1.332, the same model and effort as the main experiment.

| Step | Wall clock (incl. recompiling) | Prompt to last source edit |
|---|---:|---:|
| 0. Context | 38 s | none |
| 1. Add (70) | 79 s | 0.8 min |
| 2. Remove (70) | 38 s | 0.3 min |

- With (70), start-ups per period are at most 3 on all three RTS-GMLC days (4 and 11 before).
  The MIP objective rises on `rts_gmlc_2020-12-23` (2707509.12 to 2710446.77) and
  `rts_gmlc_2020-01-27` (1230475.37 to 1231316.48), and is unchanged on `rts_gmlc_2020-07-06`,
  where (70) does not bind.
- After the removal, `src/` and `NOTES.md` are identical to the originals, and every objective
  and bound matches the original exactly.

An earlier run, not kept here, omitted `tools/` from the working copy, so CMake failed and
the session compiled by hand. Its times were 89 s to add and 35 s to remove.
