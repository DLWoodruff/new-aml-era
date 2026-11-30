#!/bin/bash
# One timed step of the modification experiment. Same model, effort, permissions and
# event logging as ../session.sh, except that the session is persisted so that
# later steps resume it with their context intact.
#
#   session.sh <output-directory> <prompt-file> --session-id <uuid> | --resume <uuid>
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
H="$HERE/.."
GUROBI_ROOT="${GUROBI_ROOT:?set GUROBI_ROOT to your Gurobi directory}"
export GUROBI_ROOT
MODEL=claude-opus-5-5
EFFORT=high
TIME_LIMIT_SECONDS=7200
OUT="$1"; PROMPT="$2"; shift 2
mkdir -p "$OUT"
WORK="$MOD_WORK"

cp "$PROMPT" "$OUT/prompt.md"
cp "$H/settings.json" "$OUT/settings.json"
(cd "$WORK" && find . -type f -not -path './build/*' -exec sha256sum {} +) | sort -k2 > "$OUT/inputs.sha256"
{
  "$HERE/sandbox.sh" claude --version
  "$HERE/sandbox.sh" gcc --version | head -1
  "$HERE/sandbox.sh" cmake --version | head -1
  grep -E "define GRB_VERSION_(MAJOR|MINOR|TECHNICAL)" $GUROBI_ROOT/linux64/include/gurobi_c.h
  grep -E "^(PRETTY_NAME)" /etc/os-release
  echo "model=$MODEL effort=$EFFORT session: $*"
} > "$OUT/versions.txt"

ALLOWED=(
  "Read" "Edit" "Write" "Glob" "Grep"
  "Bash(cmake *)" "Bash(make)" "Bash(make *)" "Bash(gcc *)" "Bash(cc *)"
  "Bash(build/uc_solve *)" "Bash(./build/uc_solve *)" "Bash($WORK/build/uc_solve *)"
  "Bash(pdftotext *)" "Bash(pdftoppm *)" "Bash(pdfinfo *)"
  "Bash(mkdir *)" "Bash(rm -rf build)" "Bash(time *)" "Bash(timeout *)"
)

date -Is > "$OUT/start.txt"
START=$(date +%s.%N)
set +e
timeout "$TIME_LIMIT_SECONDS" "$HERE/sandbox.sh" claude -p "$(cat "$PROMPT")" \
    --model "$MODEL" \
    --effort "$EFFORT" \
    --output-format stream-json \
    --verbose \
    --strict-mcp-config \
    --permission-mode acceptEdits \
    --permission-prompts none \
    --settings "$(cat "$H/settings.json")" \
    --add-dir "$GUROBI_ROOT" \
    --allowedTools "${ALLOWED[@]}" \
    "$@" \
  < /dev/null 2> "$OUT/stderr.txt" | python3 -I "$H/stamp.py" > "$OUT/events.jsonl"
STATUS=${PIPESTATUS[0]}
set -e
END=$(date +%s.%N)
date -Is > "$OUT/end.txt"
python3 -I - "$START" "$END" "$STATUS" > "$OUT/timing.txt" <<'PY'
import sys
start, end, status = float(sys.argv[1]), float(sys.argv[2]), sys.argv[3]
print(f"wall_clock_seconds={end - start:.1f}")
print(f"wall_clock_minutes={(end - start) / 60:.2f}")
print(f"exit_status={status}")
PY
python3 -I "$H/summarize.py" "$OUT/events.jsonl" > "$OUT/summary.txt"
(cd "$WORK" && find . -type f -not -path './build/*' -exec sha256sum {} +) | sort -k2 > "$OUT/outputs.sha256"
