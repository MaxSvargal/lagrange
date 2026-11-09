#!/usr/bin/env bash
# Renders one Ansible template with the pinned ansible-core, as a test does.
#   render.sh SRC DEST [VAR=VALUE | @FILE | JSON ...]   each extra argument is an `-e`
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-$(cd -- "$SCRIPT_DIR/../../../.." && pwd)}"
. "$SCRIPT_DIR/pins.sh"

[ $# -ge 2 ] || { echo "usage: render.sh SRC DEST [EXTRA_VARS...]" >&2; exit 2; }
src="$1"
dest="$2"
shift 2

extra=(-e "@$SCRIPT_DIR/../ansible/roles/host_context/defaults/main.yml")
for var in "$@"; do
	extra+=(-e "$var")
done

exec uvx --from "ansible-core==$ANSIBLE_CORE" ansible localhost -c local \
	-m ansible.builtin.template -a "$(printf '{"src": "%s", "dest": "%s"}' "$src" "$dest")" -e ansible_become=false \
	${extra[@]+"${extra[@]}"}
