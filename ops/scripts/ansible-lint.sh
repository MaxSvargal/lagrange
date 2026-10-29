#!/usr/bin/env bash
# Lint every package's host roles at the production profile, under the host package's tool pins.
set -uo pipefail

cd "$(dirname "$0")/../../packages/lagrange_host/priv/ansible" || exit 1

if ! command -v uv >/dev/null 2>&1; then
  echo "!! uv is not installed; brew install uv" >&2
  exit 2
fi

# shellcheck source=../../packages/lagrange_host/priv/bin/pins.sh
. ../bin/pins.sh || exit 2

if [ ! -d .collections/ansible_collections ]; then
  uv tool run --from "ansible-core==${ANSIBLE_CORE}" \
    ansible-galaxy collection install -r requirements.yml -p .collections >&2 || exit 2
fi

roles_path=""
for dir in "$PWD"/../../../*/priv/ansible/roles; do
  roles_path="$roles_path${roles_path:+:}$(cd "$dir" && pwd)"
done

export ANSIBLE_COLLECTIONS_PATH="$PWD/.collections"
export ANSIBLE_DEPRECATION_WARNINGS=False
export ANSIBLE_ROLES_PATH="$roles_path"
config="$PWD/.ansible-lint"
status=0
for dir in "$PWD"/../../../*/priv/ansible; do
  (cd "$dir" && uv tool run --from "ansible-lint==${ANSIBLE_LINT}" ansible-lint -c "$config") || status=1
done
exit "$status"
