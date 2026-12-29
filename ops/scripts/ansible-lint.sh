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

# The cache of `LagrangeHost.Tools`: a fresh tree links to it and asks Galaxy for nothing.
case "$(uname)" in
Darwin) cache="$HOME/Library/Caches" ;;
*) cache="${XDG_CACHE_HOME:-$HOME/.cache}" ;;
esac
hash="$(shasum -a 256 requirements.yml | cut -d' ' -f1)"
kept="$cache/lagrange/collections/$hash"

stamped() { [ "$(cat "$1/.requirements.sha256" 2>/dev/null)" = "$hash" ]; }
swap() { perl -e 'rename $ARGV[0], $ARGV[1] or exit 1' "$1" "$2"; }

if ! stamped .collections; then
  own="$$-$RANDOM"
  if ! stamped "$kept"; then
    fresh="$kept.$own"
    install_log="$(mktemp)" || exit 2
    trap 'rm -rf "$fresh" "$install_log"' EXIT
    mkdir -p "$(dirname "$kept")" || exit 2
    if ! uv tool run --from "ansible-core==${ANSIBLE_CORE}" \
      ansible-galaxy collection install -r requirements.yml -p "$fresh" --force >"$install_log" 2>&1; then
      cat "$install_log" >&2
      exit 2
    fi
    printf %s "$hash" >"$fresh/.requirements.sha256"
    swap "$fresh" "$kept" || stamped "$kept" || exit 2
  fi
  ln -s "$kept" ".collections.$own" || exit 2
  if ! swap ".collections.$own" .collections; then
    swap .collections ".collections.stale.$own"
    swap ".collections.$own" .collections || stamped .collections || exit 2
    rm -rf ".collections.stale.$own" ".collections.$own"
  fi
fi

roles_path=""
for dir in "$PWD"/../../../*/priv/ansible/roles; do
  roles_path="$roles_path${roles_path:+:}$(cd "$dir" && pwd)"
done

export PYTHONDONTWRITEBYTECODE=1
export ANSIBLE_COLLECTIONS_PATH="$PWD/.collections"
export ANSIBLE_DEPRECATION_WARNINGS=False
export ANSIBLE_ROLES_PATH="$roles_path"
config="$PWD/.ansible-lint"
status=0
for dir in "$PWD"/../../../*/priv/ansible; do
  (cd "$dir" && uv tool run --from "ansible-lint==${ANSIBLE_LINT}" ansible-lint -c "$config") || status=1
done
exit "$status"
