#!/usr/bin/env bash
# The pawl adapter of a project on gatehouse: copy it to .loop/conf.sh. The gates
# and their paths come from .gatehouse.exs.

pawl_gates() {
  cat <<'EOF'
precommit | 10 | mix precommit | mix precommit | agent | gate
openspec | 20 | mix gatehouse.openspec.check | mix gatehouse.openspec.check | agent | gate
prepush | 30 | mix prepush | mix prepush | agent | gate
EOF
}

pawl_quarantine_pattern() {
  printf '%s' '@(tag|describetag|moduletag)[[:space:]]+:?(skip|quarantine)'
}
