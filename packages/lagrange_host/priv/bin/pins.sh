# shellcheck shell=bash
# shellcheck source=packages/lagrange_host/priv/bin/old-names.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/old-names.sh"
# Sourced. Sets ANSIBLE_CORE, ANSIBLE_LINT and MOLECULE from the pin file, the package's priv/ansible/tools.pin unless LAGRANGE_PIN_FILE names another.
_pin_file="${LAGRANGE_PIN_FILE:-$(dirname -- "${BASH_SOURCE[0]}")/../ansible/tools.pin}"
[ -r "$_pin_file" ] || { echo "no pin file at $_pin_file" >&2; return 1 2>/dev/null || exit 1; }
# shellcheck disable=SC1090
. "$_pin_file"
[ -n "${ANSIBLE_CORE:-}" ] || { echo "$_pin_file names no ANSIBLE_CORE" >&2; return 1 2>/dev/null || exit 1; }
unset _pin_file
