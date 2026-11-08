#!/usr/bin/env bash
# Runs a product's production-host graders on its host (deployment/FR-267).
#
#   --push USER@HOST   from the product checkout: copy the tree into the host's
#                      /opt/<product>/build, then run this script's host half there
#   CHANGE_ID          run every grader of that change (mix openspec.ash.verify)
#   --file PATH        run that test file, relative to the checkout; repeatable
#   --only TAG         with --file: only the tests tagged TAG
#   --root             run as root, for the graders that observe the host itself
#
# With no change id and no --file it runs the tests tagged production_host. Runs as
# the build account inside a user namespace, as a release slot does. LAGRANGE_PRODUCT
# names the product; mix host.graders sets it from ops/host.exs.
set -euo pipefail

PRODUCT="${LAGRANGE_PRODUCT:?LAGRANGE_PRODUCT names the product}"
export LAGRANGE_PRODUCT="$PRODUCT"
BUILD_DIR="${LAGRANGE_BUILD_DIR:-/opt/$PRODUCT/build}"
ENV_FILE="${LAGRANGE_ENV_FILE:-/etc/$PRODUCT/$PRODUCT.env}"
TOOLCHAIN_WRAPPER="/usr/local/bin/$PRODUCT-mise"
MARKER="/etc/$PRODUCT/production-host"
CHANGE=""
PUSH_TARGET=""
FILES=()
ONLY=""
AS_ROOT=""

say() { printf 'graders: %s\n' "$*"; }
die() {
	printf 'graders: %s\n' "$*" >&2
	exit 1
}

while [ $# -gt 0 ]; do
	case "$1" in
	-h | --help)
		sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
		exit 0
		;;
	--push)
		PUSH_TARGET="${2:-}"
		[ -n "$PUSH_TARGET" ] || die "--push needs USER@HOST"
		shift 2
		;;
	--file)
		[ -n "${2:-}" ] || die "--file needs a path"
		FILES+=("$2")
		shift 2
		;;
	--only)
		ONLY="${2:-}"
		[ -n "$ONLY" ] || die "--only needs a tag"
		shift 2
		;;
	--root)
		AS_ROOT=--root
		shift
		;;
	-*) die "unknown option: $1" ;;
	*)
		CHANGE="$1"
		shift
		;;
	esac
done

if [ -n "$PUSH_TARGET" ]; then
	REPO_ROOT="${LAGRANGE_PRODUCT_ROOT:-$(git rev-parse --show-toplevel)}"
	say "copying $REPO_ROOT to $PUSH_TARGET:$BUILD_DIR"
	rsync -az --delete --rsync-path='sudo -n rsync' \
		--exclude .git --exclude _build --exclude deps --exclude node_modules \
		--exclude .claude/worktrees --exclude .elixir_ls --exclude .env \
		"$REPO_ROOT/" "$PUSH_TARGET:$BUILD_DIR/"

	args=()
	for f in "${FILES[@]+"${FILES[@]}"}"; do args+=(--file "$f"); done
	[ -z "$ONLY" ] || args+=(--only "$ONLY")
	[ -z "$AS_ROOT" ] || args+=("$AS_ROOT")
	[ -z "$CHANGE" ] || args+=("$CHANGE")
	remote="$(printf ' %q' "${args[@]+"${args[@]}"}")"

	# shellcheck disable=SC2029
	exec ssh "$PUSH_TARGET" ". /etc/$PRODUCT/accounts.env
sudo -n chown -R \"\$LAGRANGE_BUILD_USER:\$LAGRANGE_BUILD_USER\" $BUILD_DIR
for dir in $BUILD_DIR/deps/lagrange/packages/lagrange_host/priv/bin $BUILD_DIR/packages/lagrange_host/priv/bin; do
	[ -x \"\$dir/graders.sh\" ] && exec sudo -n env LAGRANGE_PRODUCT=$PRODUCT \"\$dir/graders.sh\"$remote
done
echo 'graders: $BUILD_DIR holds no lagrange_host; deploy first' >&2
exit 1"
fi

[ "$(id -u)" -eq 0 ] || die "runs as root on the host; from a checkout pass --push USER@HOST"
[ -f "$BUILD_DIR/mix.exs" ] || die "$BUILD_DIR holds no checkout; push one with --push"
# shellcheck source=packages/lagrange_host/priv/bin/accounts.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/accounts.sh" || exit 1
AS="${LAGRANGE_AS:-/usr/local/bin/lagrange-as}"
BUILD_USER="${LAGRANGE_BUILD_USER:?accounts.env names no LAGRANGE_BUILD_USER}"
[ -x "$AS" ] || die "$AS is missing; converge the host with --tags toolchain"
[ -x "$TOOLCHAIN_WRAPPER" ] || die "$TOOLCHAIN_WRAPPER is missing; converge the host with --tags toolchain"
[ -f "$MARKER" ] || die "$MARKER is absent, so every production-host scenario would report UNGRADED; converge the host"
[ -f "$ENV_FILE" ] || die "$ENV_FILE is absent; converge the host"

set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

db_user="$(printf '%s' "${DATABASE_URL:-}" | sed -n 's|^[a-z]*://\([^:]*\):.*|\1|p')"
LAGRANGE_TEST_DB_PASSWORD="$(printf '%s' "${DATABASE_URL:-}" | sed -n 's|^[a-z]*://[^:]*:\([^@]*\)@.*|\1|p')"
LAGRANGE_TEST_DB_PASSWORD="$(printf '%b' "${LAGRANGE_TEST_DB_PASSWORD//%/\\x}")"
[ -n "$db_user" ] && [ -n "$LAGRANGE_TEST_DB_PASSWORD" ] ||
	die "could not read the database account out of DATABASE_URL in $ENV_FILE"
export LAGRANGE_TEST_DB_PASSWORD LAGRANGE_TEST_DB_HOST=127.0.0.1 LAGRANGE_TEST_DB_PORT=5432
export HOME="/opt/$PRODUCT" MIX_ENV=test
export TMPDIR="${LAGRANGE_BUILD_HOME:-/opt/$PRODUCT}/grader-tmp"
install -d -m 0700 -o "$BUILD_USER" -g "$BUILD_USER" "$TMPDIR"

test_db="${PRODUCT//-/_}_test"
runuser -u postgres -- psql -p 5432 -tAc "SELECT 1 FROM pg_database WHERE datname = '$test_db'" | grep 1 >/dev/null ||
	runuser -u postgres -- psql -p 5432 -qc "CREATE DATABASE $test_db OWNER $db_user"

if [ "${#FILES[@]}" -gt 0 ]; then
	say "running ${FILES[*]}${ONLY:+ (--only $ONLY)}"
	cmd=(mix test "${FILES[@]}" --color ${ONLY:+--only "$ONLY"})
elif [ -n "$CHANGE" ]; then
	say "running every grader of $CHANGE"
	cmd=(mix openspec.ash.verify "$CHANGE")
else
	say "running the tests tagged production_host"
	cmd=(mix test --color --only production_host)
fi

cd "$BUILD_DIR"
if [ -n "$AS_ROOT" ]; then
	exec "$TOOLCHAIN_WRAPPER" "${cmd[@]}"
fi
exec "$AS" -n -e "$BUILD_USER" env -C "$BUILD_DIR" "XDG_RUNTIME_DIR=/run/user/$(id -u "$BUILD_USER")" \
	unshare --user --map-auto --map-root-user -- "$TOOLCHAIN_WRAPPER" "${cmd[@]}"
