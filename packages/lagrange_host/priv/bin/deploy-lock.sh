# shellcheck shell=bash
# Sourced by a deploy's host half (deployment/FR-081): one deploy at a time per host,
# and one line per deploy in deploys.log: SHA OPERATOR START END OUTCOME.
# The product comes from LAGRANGE_PRODUCT, its `ops/host.exs` release (deployment/FR-093).
# The directory is the cutover account's, which converge creates (deployment/FR-1499).
DEPLOY_LOCK="${LAGRANGE_DEPLOY_LOCK:-/var/lib/lagrange/${LAGRANGE_PRODUCT:?deploy-lock: set LAGRANGE_PRODUCT}/deploy/deploy.lock}"
DEPLOY_LOG="${LAGRANGE_DEPLOY_LOG:-/var/lib/lagrange/${LAGRANGE_PRODUCT:?deploy-lock: set LAGRANGE_PRODUCT}/deploy/deploys.log}"
DEPLOY_OUTCOME="${LAGRANGE_DEPLOY_OUTCOME:-/var/lib/lagrange/${LAGRANGE_PRODUCT:?deploy-lock: set LAGRANGE_PRODUCT}/deploy/deploy.outcome}"

_deploy_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# deploy_begin SHA: take the lock or name the deploy holding it; on success the exit trap
# appends the deploy's line. Under LAGRANGE_DEPLOY_HELD=SHA, a step the deploy SHA runs while
# holding the lock goes on under it, and the deploy's own trap writes the line.
deploy_begin() {
	local holder_sha holder_start
	if [ -n "${LAGRANGE_DEPLOY_HELD:-}" ]; then
		read -r holder_sha _ <"$DEPLOY_LOCK" 2>/dev/null || true
		exec 8>>"$DEPLOY_LOCK"
		if flock -n 8 || [ "$holder_sha" != "$LAGRANGE_DEPLOY_HELD" ]; then
			exec 8>&-
			printf 'deploy: no deploy of %s holds the lock\n' "$LAGRANGE_DEPLOY_HELD" >&2
			return 1
		fi
		exec 8>&-
		return 0
	fi
	_deploy_sha="$1"
	_deploy_start="$(_deploy_now)"
	mkdir -p "$(dirname "$DEPLOY_LOCK")" "$(dirname "$DEPLOY_LOG")" "$(dirname "$DEPLOY_OUTCOME")"
	exec 9>>"$DEPLOY_LOCK"
	if ! flock -n 9; then
		read -r holder_sha holder_start <"$DEPLOY_LOCK" || true
		printf 'deploy: another deploy is running: %s since %s\n' "${holder_sha:-unknown}" "${holder_start:-unknown}" >&2
		return 1
	fi
	printf '%s %s\n' "$_deploy_sha" "$_deploy_start" >"$DEPLOY_LOCK"
	install -m 0600 /dev/null "$DEPLOY_OUTCOME"
	[ -z "${LAGRANGE_CUTOVER_USER:-}" ] || chown "$LAGRANGE_CUTOVER_USER" "$DEPLOY_OUTCOME" 2>/dev/null || true
	trap deploy_end EXIT
}

deploy_end() {
	local status=$? outcome="${DEPLOY_OK_OUTCOME:-ok}"
	if [ "$status" -ne 0 ]; then
		outcome=failed
	elif [ "$(cat "$DEPLOY_OUTCOME" 2>/dev/null || true)" = degraded ]; then
		outcome=degraded
	fi
	[ -e "$DEPLOY_LOG" ] || install -m 0644 /dev/null "$DEPLOY_LOG"
	printf '%s %s %s %s %s\n' "$_deploy_sha" "${SUDO_USER:-$(id -un)}" "$_deploy_start" "$(_deploy_now)" "$outcome" >>"$DEPLOY_LOG"
	rm -f "$DEPLOY_OUTCOME"
}

# build_lock: one build at a time across a host that carries a ledger, while deploys of other
# products stay concurrent (deployment/FR-209/S8). build_unlock gives it back.
build_lock() {
	local ledger="${LAGRANGE_HOST_LEDGER:-/etc/lagrange/host.json}" lock="${LAGRANGE_BUILD_LOCK:-/run/lagrange/build.lock}"
	[ -e "$ledger" ] && [ -r "$lock" ] || return 0
	exec 7<"$lock"
	flock -n 7 && return 0
	printf 'deploy: another product builds on this host; waiting for %s\n' "$lock" >&2
	flock 7
}

build_unlock() { exec 7<&-; }
