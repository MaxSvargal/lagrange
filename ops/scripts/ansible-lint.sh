#!/usr/bin/env bash
# Lint the host package's roles at the production profile, under the package's tool pins.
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

export ANSIBLE_COLLECTIONS_PATH="$PWD/.collections"
uv tool run --from "ansible-lint==${ANSIBLE_LINT}" ansible-lint
