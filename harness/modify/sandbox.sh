#!/bin/bash
# Same isolation as ../sandbox.sh, with two differences: the working directory
# is a per-run copy ($MOD_WORK), and $MOD_PROJ is bound as ~/.claude/projects so that one
# session can be resumed across the steps. Nothing else from ~/.claude is visible.
set -euo pipefail
: "${MOD_WORK:?}" "${MOD_PROJ:?}"
GUROBI_ROOT="${GUROBI_ROOT:?set GUROBI_ROOT to your Gurobi directory}"
CLAUDE_BIN="${CLAUDE_BIN:-$(readlink -f "$(command -v claude)")}"
CREDENTIALS="$HOME/.claude/.credentials.json"

exec bwrap \
  --ro-bind / / \
  --dev /dev \
  --proc /proc \
  --tmpfs /tmp \
  --tmpfs /run/user \
  --tmpfs /home \
  --bind "$MOD_WORK" "$MOD_WORK" \
  --ro-bind "$GUROBI_ROOT" "$GUROBI_ROOT" \
  --ro-bind "$CLAUDE_BIN" "$HOME/.local/bin/claude" \
  --bind "$CREDENTIALS" "$CREDENTIALS" \
  --bind "$MOD_PROJ" "$HOME/.claude/projects" \
  --chdir "$MOD_WORK" \
  --die-with-parent \
  env -i \
    HOME="$HOME" \
    USER="$USER" \
    LANG=C.UTF-8 \
    TMPDIR=/tmp \
    PATH="$HOME/.local/bin:/usr/bin:/bin" \
    GUROBI_HOME="$GUROBI_ROOT/linux64" \
    LD_LIBRARY_PATH="$GUROBI_ROOT/linux64/lib" \
    GRB_LICENSE_FILE="$GUROBI_ROOT/license/gurobi.lic" \
    CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 \
    BASH_DEFAULT_TIMEOUT_MS=900000 \
    BASH_MAX_TIMEOUT_MS=3600000 \
  "$@"
