# shellcheck shell=bash
# Sourced: REPO_ROOT names the checkout. Sets ANSIBLE_CORE, ANSIBLE_LINT and MOLECULE from the pin file.
_pin_file="${AXONN_PIN_FILE:-$REPO_ROOT/ops/ansible/tools.pin}"
[ -r "$_pin_file" ] || { echo "no pin file at $_pin_file" >&2; return 1 2>/dev/null || exit 1; }
# shellcheck disable=SC1090
. "$_pin_file"
[ -n "${ANSIBLE_CORE:-}" ] || { echo "$_pin_file names no ANSIBLE_CORE" >&2; return 1 2>/dev/null || exit 1; }
unset _pin_file
