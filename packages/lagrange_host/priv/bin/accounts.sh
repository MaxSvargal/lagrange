# shellcheck shell=bash
# shellcheck source=packages/lagrange_host/priv/bin/old-names.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/old-names.sh"
# Sourced: sets LAGRANGE_{SERVE,BUILD,CUTOVER,GATEWAY}_{USER,HOME} from the file the host converge renders.
_accounts_env="${LAGRANGE_ACCOUNTS_ENV:-/etc/${LAGRANGE_PRODUCT:?accounts: set LAGRANGE_PRODUCT}/accounts.env}"
if [ ! -r "$_accounts_env" ]; then
	printf '%s is missing; converge the host with --tags accounts_env\n' "$_accounts_env" >&2
	return 1 2>/dev/null || exit 1
fi
# shellcheck disable=SC1090
. "$_accounts_env"
# shellcheck source=packages/lagrange_host/priv/bin/old-names.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/old-names.sh"
unset _accounts_env
