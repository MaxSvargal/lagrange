# shellcheck shell=bash
# Sourced. Until 2026-12-31 a host script variable set only under its old
# AXONN_ name is exported under its LAGRANGE_ name, with one line naming it
# (deployment/FR-099).
for _name in ROOT RELEASE PRODUCT_ENV ASSET_APPS DEPLOY_MARKER KEEP_RELEASES KEEP_STAGED SLOT_ENV \
	HEALTH_WINDOW EDGE_SETTLE EDGE_ASK SYSTEMCTL JOURNALCTL SLOT_HEALTH CGROUP_ROOT SELF_CGROUP \
	DEPLOY_LOCK DEPLOY_LOG DEPLOY_OUTCOME ACCOUNTS_ENV BUILD_DIR GATEWAY_ROOT PLAYBOOK PIN_FILE \
	REPO_ROOT HOST_ANSIBLE ADMIN_USER \
	SERVE_USER SERVE_HOME BUILD_USER BUILD_HOME CUTOVER_USER CUTOVER_HOME GATEWAY_USER GATEWAY_HOME; do
	_old="AXONN_$_name"
	_new="LAGRANGE_$_name"
	if [ -z "${!_new+x}" ] && [ -n "${!_old+x}" ]; then
		export "$_new=${!_old}"
		printf '%s is read until 2026-12-31; set %s\n' "$_old" "$_new" >&2
	fi
done
unset _name _old _new
