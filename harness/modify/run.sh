#!/bin/bash
# Timed modification experiment. From this directory, in a plain terminal:
#
#   ./run.sh
#
# Step 0 (context): a fresh session reads formulation.tex, NOTES.md and the source, and builds.
# Step 1 (add):     the harness inserts constraint (70) into formulation.tex; the resumed
#                   session updates the program and rebuilds; it runs no solves.
# Step 2 (remove):  the harness restores formulation.tex; same prompt as step 1.
# Each step's wall-clock time is in runs/<ts>/stepN_*/timing.txt. Checks between steps are
# done by the harness and are not timed. Nothing is asked of a person during the run.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROG="$HERE/../../program"; DATA="$HERE/../../data"
RUN="$HERE/runs/$(date +%Y%m%d-%H%M%S)"
export MOD_WORK="$RUN/work" MOD_PROJ="$RUN/claude_projects"
mkdir -p "$MOD_WORK" "$MOD_PROJ"

# The program as reported in the note, its notes and results, the data, and the formulation.
cp -r "$PROG/src" "$PROG/tools" "$PROG/CMakeLists.txt" "$PROG/NOTES.md" "$PROG/RESULTS.md" "$PROG/DATA_FORMAT.md" "$MOD_WORK/"
mkdir -p "$MOD_WORK/data"; cp "$DATA"/*.json "$MOD_WORK/data/"
cp "$HERE/formulation_base.tex" "$MOD_WORK/formulation.tex"
cp -r "$MOD_WORK/src" "$RUN/src_original"
cp "$MOD_WORK/NOTES.md" "$RUN/NOTES_original.md"

ID=$(python3 -I -c 'import uuid; print(uuid.uuid4())')
echo "$ID" > "$RUN/session_id.txt"

"$HERE/session.sh" "$RUN/step0_context" "$HERE/LOAD.md" --session-id "$ID"
python3 -I "$HERE/verify.py" "$MOD_WORK" "$RUN/step0_context/verification"
cp -r "$MOD_WORK/src" "$RUN/src_after_step0"

cp "$HERE/formulation_added.tex" "$MOD_WORK/formulation.tex"
"$HERE/session.sh" "$RUN/step1_add" "$HERE/CHANGE.md" --resume "$ID"
python3 -I "$HERE/verify.py" "$MOD_WORK" "$RUN/step1_add/verification"
cp -r "$MOD_WORK/src" "$RUN/src_after_step1"; cp "$MOD_WORK/NOTES.md" "$RUN/NOTES_after_step1.md"
diff -ru "$RUN/src_original" "$RUN/src_after_step1" > "$RUN/step1_add/src.diff" || true

cp "$HERE/formulation_base.tex" "$MOD_WORK/formulation.tex"
"$HERE/session.sh" "$RUN/step2_remove" "$HERE/CHANGE.md" --resume "$ID"
python3 -I "$HERE/verify.py" "$MOD_WORK" "$RUN/step2_remove/verification"
cp -r "$MOD_WORK/src" "$RUN/src_after_step2"; cp "$MOD_WORK/NOTES.md" "$RUN/NOTES_after_step2.md"
diff -ru "$RUN/src_original" "$RUN/src_after_step2" > "$RUN/step2_remove/src_vs_original.diff" || true
diff -u "$RUN/NOTES_original.md" "$RUN/NOTES_after_step2.md" > "$RUN/step2_remove/notes_vs_original.diff" || true

for s in step0_context step1_add step2_remove; do
  echo "== $s"; cat "$RUN/$s/timing.txt"; grep -E "duration_api_ms|total_cost_usd|num_turns|permission_denials|isolation_audit" "$RUN/$s/summary.txt"
  cat "$RUN/$s/verification/verify.txt"
done
echo "src differs from original after removal: $([[ -s $RUN/step2_remove/src_vs_original.diff ]] && echo yes || echo no)"
echo "Run directory: $RUN"
