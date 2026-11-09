#!/usr/bin/env bash
# Deploys a product that ships no ops/host/deploy.sh of its own (deployment/FR-098/S3).
#
#   --push USER@HOST   from the product checkout: refuse a tree with changes HEAD
#                      does not hold, send HEAD into the host's /opt/<product>/build
#                      checkout as the build account, seed deps/lagrange there with
#                      the framework revision mix.lock pins when it is a git dep,
#                      fetch its dependencies, then run this script's host half there;
#                      before sending, converge LAGRANGE_PUSH_TAGS on LAGRANGE_HOST with
#                      mix host.converge (deployment/FR-267)
#   --host SHA         on the host, as root: take the deploy lock, build SHA as the
#                      build account, run the after_build steps as the build account
#                      in the checkout, then the before_cutover steps, activate it
#                      as the cutover account
#   --rollback         on the host, as root: under the same lock, run the
#                      before_cutover steps for the previous release, switch to it
#   --no-start         with --push or --host: activate without starting the release
#
# The product is LAGRANGE_PRODUCT (host.deploy sets it from ops/host.exs). The steps are
# LAGRANGE_DEPLOY_STEPS, one `phase path` per line in manifest order (deployment/FR-273,
# FR-274): each gets LAGRANGE_PRODUCT and LAGRANGE_RELEASE_DIR, a before_cutover step runs
# as root with LAGRANGE_DEPLOY_HELD, and the first that fails stops the deploy.
set -euo pipefail

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
BUILD_DIR="${LAGRANGE_BUILD_DIR:-/opt/$PRODUCT/build}"
ROOT="${LAGRANGE_ROOT:-/opt/$PRODUCT}"
export LAGRANGE_ACCOUNTS_ENV="${LAGRANGE_ACCOUNTS_ENV:-/etc/$PRODUCT/accounts.env}"
PUSH_TARGET=""
HOST_SHA=""
NO_START=""
ROLLBACK=""

while [ $# -gt 0 ]; do
	case "$1" in
	--push)
		shift
		PUSH_TARGET="${1:-}"
		;;
	--host)
		shift
		HOST_SHA="${1:-}"
		;;
	--no-start) NO_START=--no-start ;;
	--rollback) ROLLBACK=1 ;;
	-h | --help)
		sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
		exit 0
		;;
	*)
		printf 'deploy.sh: unknown argument: %s\n' "$1" >&2
		exit 2
		;;
	esac
	shift
done

say() { printf 'deploy: %s\n' "$*"; }
die() {
	printf 'deploy: %s\n' "$*" >&2
	exit 1
}
sq() {
	local q="'"
	printf "'%s'" "${1//$q/$q\\$q$q}"
}

host_bin() {
	local dir
	for dir in "$BUILD_DIR/deps/lagrange/packages/lagrange_host/priv/bin" "$BUILD_DIR/packages/lagrange_host/priv/bin"; do
		[ -x "$dir/release.sh" ] && {
			printf '%s\n' "$dir"
			return 0
		}
	done
	return 1
}

run_steps() {
	local phase="$1" release="$2" line step
	while IFS= read -r line; do
		[ "${line%% *}" = "$phase" ] || continue
		step="${line#* }"
		say "$phase $step"
		if [ "$phase" = after_build ]; then
			(cd "$BUILD_DIR" && ${slice[@]+"${slice[@]}"} "$AS" "$LAGRANGE_BUILD_USER" env LAGRANGE_PRODUCT="$PRODUCT" \
				LAGRANGE_RELEASE_DIR="$release" "$step" </dev/null)
		else
			LAGRANGE_PRODUCT="$PRODUCT" LAGRANGE_RELEASE_DIR="$release" LAGRANGE_DEPLOY_HELD="$_deploy_sha" \
				"$step" </dev/null
		fi || die "the $phase step $step exited $?; the serving release is untouched"
	done <<<"${LAGRANGE_DEPLOY_STEPS:-}"
}

if [ -n "$PUSH_TARGET" ]; then
	REPO_ROOT="${LAGRANGE_PRODUCT_ROOT:-$(git rev-parse --show-toplevel)}"
	changed="$(git -C "$REPO_ROOT" status --porcelain --untracked-files=all)"
	[ -z "$changed" ] || die "the checkout has changes HEAD does not hold; commit or remove them first:
$changed"
	sha="$(git -C "$REPO_ROOT" rev-parse HEAD)"
	build="$(sq "$BUILD_DIR")"
	# The framework's origin can be private, so a git pin travels with the push and is
	# seeded at the locked revision; mix deps.get then finds it and fetches nothing.
	read -r FRAMEWORK_URL FRAMEWORK_REV <<<"$(sed -n 's/^ *"lagrange": {:git, "\([^"]*\)", "\([0-9a-f]\{40\}\)".*/\1 \2/p' "$REPO_ROOT/mix.lock" 2>/dev/null)" || true
	FRAMEWORK="$REPO_ROOT/deps/lagrange"
	seed=""
	if [ -n "$FRAMEWORK_REV" ]; then
		[ "$(git -C "$FRAMEWORK" rev-parse HEAD 2>/dev/null)" = "$FRAMEWORK_REV" ] ||
			die "$FRAMEWORK is not at $FRAMEWORK_REV, the lagrange revision mix.lock pins; run mix deps.get"
		seed="as_build mkdir -p $build/deps/lagrange
[ -d $build/deps/lagrange/.git ] || as_build git -C $build/deps/lagrange init -q
as_build git -C $build/deps/lagrange config remote.origin.url $(sq "$FRAMEWORK_URL")
as_build git -C $build/deps/lagrange fetch -q \"\$bundle\" HEAD
as_build git -C $build/deps/lagrange checkout -q --force --detach $FRAMEWORK_REV"
	fi
	if [ -n "${LAGRANGE_PUSH_TAGS:-}" ]; then
		say "converging $LAGRANGE_PUSH_TAGS on ${LAGRANGE_HOST:-every host}"
		(cd "$REPO_ROOT" && mix host.converge ${LAGRANGE_HOST:+--host "$LAGRANGE_HOST"} -- --tags "$LAGRANGE_PUSH_TAGS") ||
			die "the host roles did not converge (the failed task is in the output above); nothing was sent or built and the running release is untouched"
	fi
	prelude="set -e
bundle=\$(mktemp)
trap 'rm -f \"\$bundle\"' EXIT
cat >\"\$bundle\"
chmod 0644 \"\$bundle\"
. $(sq "$LAGRANGE_ACCOUNTS_ENV")
AS=\"\${LAGRANGE_AS:-/usr/local/bin/lagrange-as}\"
as_build() { sudo -n \"\$AS\" -n \"\$LAGRANGE_BUILD_USER\" \"\$@\"; }"
	steps=""
	[ -z "${LAGRANGE_DEPLOY_STEPS:-}" ] || steps="LAGRANGE_DEPLOY_STEPS=$(sq "$LAGRANGE_DEPLOY_STEPS")"
	say "sending $sha to $PUSH_TARGET:$BUILD_DIR"

	# shellcheck disable=SC2029
	git -C "$REPO_ROOT" bundle create - HEAD | ssh "$PUSH_TARGET" "$prelude
sudo -n install -d -o \"\$LAGRANGE_BUILD_USER\" -g \"\$LAGRANGE_BUILD_USER\" $build
[ -d $build/.git ] || as_build git -C $build init -q
as_build git -C $build fetch -q \"\$bundle\" HEAD
as_build git -C $build checkout -q --force --detach $sha
as_build git -C $build clean -q -ffd"

	[ -z "$seed" ] || say "sending lagrange $FRAMEWORK_REV to $PUSH_TARGET:$BUILD_DIR/deps/lagrange"
	# shellcheck disable=SC2029
	if [ -n "$seed" ]; then git -C "$FRAMEWORK" bundle create - HEAD; fi | ssh "$PUSH_TARGET" "$prelude
$seed
cd $build && sudo -n \"\$AS\" \"\$LAGRANGE_BUILD_USER\" env MIX_ENV=prod mix deps.get --only prod >/dev/null
for dir in $build/deps/lagrange/packages/lagrange_host/priv/bin $build/packages/lagrange_host/priv/bin; do
	[ -x \"\$dir/deploy.sh\" ] && exec sudo -n env LAGRANGE_PRODUCT=$PRODUCT $steps \"\$dir/deploy.sh\" --host $sha $NO_START
done
echo deploy: $build holds no lagrange_host after mix deps.get >&2
exit 1"
	exit 0
fi

[ "$(id -u)" -eq 0 ] || die "--host and --rollback run as root on the host"
AS="$(sed -n 's/^LAGRANGE_AS=//p' "$LAGRANGE_ACCOUNTS_ENV" 2>/dev/null)"
AS="${AS:-/usr/local/bin/lagrange-as}"
[ -x "$AS" ] || die "$AS is missing; converge the host with --tags toolchain"
BIN="$(host_bin)" || die "$BUILD_DIR holds no lagrange_host; deploy with --push"
# shellcheck source=packages/lagrange_host/priv/bin/deploy-lock.sh
. "$BIN/deploy-lock.sh"
# shellcheck source=packages/lagrange_host/priv/bin/accounts.sh
. "$BIN/accounts.sh" || exit 1
cd "$BUILD_DIR"

if [ -n "$ROLLBACK" ]; then
	previous="$(basename "$(readlink "$ROOT/deployed/previous" 2>/dev/null || echo none)")"
	DEPLOY_OK_OUTCOME=rollback
	deploy_begin "$previous" || exit 1
	run_steps before_cutover "$ROOT/deployed/$previous"
	say "roll back to $previous as $LAGRANGE_CUTOVER_USER"
	"$AS" -n "$LAGRANGE_CUTOVER_USER" env LAGRANGE_PRODUCT="$PRODUCT" "$BIN/release.sh" rollback
	exit 0
fi

[ -n "$HOST_SHA" ] || die "pass --push USER@HOST from a checkout"
deploy_begin "$HOST_SHA" || exit 1
[ "$(git -c safe.directory="$BUILD_DIR" rev-parse HEAD)" = "$HOST_SHA" ] || die "$BUILD_DIR is not at $HOST_SHA"

say "build $HOST_SHA as $LAGRANGE_BUILD_USER"
slice=()
[ ! -d "/sys/fs/cgroup/$PRODUCT.slice/$PRODUCT-build.slice" ] || slice=(systemd-run --scope --quiet --collect "--slice=$PRODUCT-build.slice" --)
digest="$(${slice[@]+"${slice[@]}"} "$AS" "$LAGRANGE_BUILD_USER" env LAGRANGE_PRODUCT="$PRODUCT" "$BIN/release.sh" build "$HOST_SHA")"
if grep -q '^after_build ' <<<"${LAGRANGE_DEPLOY_STEPS:-}"; then
	run_steps after_build "$ROOT/releases/$HOST_SHA"
	digest="$("$AS" "$LAGRANGE_BUILD_USER" env LAGRANGE_PRODUCT="$PRODUCT" "$BIN/release.sh" digest "$ROOT/releases/$HOST_SHA")"
fi
digest="${digest##*$'\n'}"
# The content digest a promotion checks; mix host.deploy --json reads this line.
printf 'digest: %s\n' "$digest"
run_steps before_cutover "$ROOT/releases/$HOST_SHA"

say "activate $HOST_SHA as $LAGRANGE_CUTOVER_USER"
"$AS" -n "$LAGRANGE_CUTOVER_USER" env LAGRANGE_PRODUCT="$PRODUCT" \
	"$BIN/release.sh" activate ${NO_START:+"$NO_START"} "$HOST_SHA" "$digest"
