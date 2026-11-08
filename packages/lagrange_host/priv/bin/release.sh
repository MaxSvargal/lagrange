#!/usr/bin/env bash
#
# The pipeline's release stages: build once, deploy by switching release slots,
# roll back by switching back (deployment/FR-020, FR-026, FR-070, FR-072,
# FR-222).
#
#   build SHA            as <product>-ci, in a checkout of SHA: assemble the
#                        release, with its own ops/ansible, into releases/SHA
#                        and print its digest; build the locked ex_sandbox's
#                        gateway release when the gateway root has none; record
#                        each one's gateway wire versions in its GATEWAY_WIRE
#   activate SHA DIGEST  as <product>-deploy: seal releases/SHA into deployed/SHA,
#                        refuse a copy whose digest differs, probe a sandbox
#                        launch, run setup from it in the idle slot, start the
#                        idle slot and switch to it once it answers its health
#                        check; the serving slot drains only after that.
#                        While the gateway unit runs, a release that shares
#                        no wire version with the running gateway switches
#                        nothing: the gateway step goes first
#     --no-start         first install: seal, link slot a and current, start nothing
#     --in-place         restart <product>.service on the new release instead of
#                        switching slots; on failure restore the previous release
#   rollback             as <product>-deploy: the same switch toward previous,
#                        under the same wire check
#   internal-port        print the serving slot's internal endpoint port
#   prune                remove releases nothing points at, oldest first
#   digest DIR           print the content digest of a release directory
#   sbom DIR             write DIR/bom.json, the CycloneDX SBOM of the locked
#                        dependencies, when the product depends on sbom
#
# The release name (LAGRANGE_RELEASE) and the layout root (LAGRANGE_ROOT) come from the
# environment or ops/host/product.env:
#
#   releases/<sha>/      staged by the build stage, owned by <product>-ci
#   deployed/<sha>/      sealed copies, owned by <product>-deploy
#   deployed/slot-a, -b  -> <sha>, what <product>@a and <product>@b run
#   deployed/current     -> <sha>, the serving slot's release
#   deployed/previous    -> <sha>, the rollback target
#
set -euo pipefail

PRODUCT_ENV="${LAGRANGE_PRODUCT_ENV:-ops/host/product.env}"

setting() {
	[ -r "$PRODUCT_ENV" ] && sed -n "s/^LAGRANGE_$1=//p" "$PRODUCT_ENV" | tail -n 1
}

ROOT="${LAGRANGE_ROOT:-$(setting ROOT)}"
[ -n "$ROOT" ] || {
	printf 'release: LAGRANGE_ROOT is in neither the environment nor %s\n' "$PRODUCT_ENV" >&2
	exit 1
}
ASSET_APPS="${LAGRANGE_ASSET_APPS:-$(setting ASSET_APPS)}"
RELEASE_NAME="${LAGRANGE_RELEASE:-$(setting RELEASE)}"
[ -n "$RELEASE_NAME" ] || {
	printf 'release: LAGRANGE_RELEASE is in neither the environment nor %s\n' "$PRODUCT_ENV" >&2
	exit 1
}
PRODUCT="${LAGRANGE_PRODUCT:-$RELEASE_NAME}"
RELEASES="$ROOT/releases"
DEPLOYED="$ROOT/deployed"
CURRENT="$DEPLOYED/current"
PREVIOUS="$DEPLOYED/previous"
MARKER="${LAGRANGE_DEPLOY_MARKER:-/run/$PRODUCT-deploy/$PRODUCT/active}"
KEEP="${LAGRANGE_KEEP_RELEASES:-5}"
KEEP_STAGED="${LAGRANGE_KEEP_STAGED:-5}"
UNITS=("$PRODUCT-setup.service" "$PRODUCT.service" "$PRODUCT-ready.service")
LEGACY="$PRODUCT.service"
SLOTS=(a b)
SLOT_ENV="${LAGRANGE_SLOT_ENV:-/etc/$PRODUCT}"
HEALTH_WINDOW="${LAGRANGE_HEALTH_WINDOW:-120}"
EDGE_SETTLE="${LAGRANGE_EDGE_SETTLE:-2}"
EDGE_ASK="${LAGRANGE_EDGE_ASK:-$(setting EDGE_ASK)}"

# shellcheck source=packages/lagrange_host/priv/bin/gateway.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/gateway.sh"

say() { printf 'release: %s\n' "$*" >&2; }
die() {
	printf 'release: %s\n' "$*" >&2
	logger -t "$PRODUCT-deploy" -p user.err -- "$*" 2>/dev/null || true
	exit 1
}

systemctl_as_deploy() {
	if [ -n "${LAGRANGE_SYSTEMCTL:-}" ]; then
		"$LAGRANGE_SYSTEMCTL" "$@"
	else
		sudo -n /usr/bin/systemctl "$@"
	fi
}

unit_tail() {
	"${LAGRANGE_JOURNALCTL:-journalctl}" -u "$1" -n 20 --no-pager -o cat 2>/dev/null | sed 's/^/release:   /' >&2 || true
}

systemctl_query() {
	"${LAGRANGE_SYSTEMCTL:-/usr/bin/systemctl}" "$@"
}

if command -v sha256sum >/dev/null 2>&1; then
	SHA256=(sha256sum)
else
	SHA256=(shasum -a 256)
fi

valid_sha() {
	case "$1" in
	*[!0-9a-f]* | '') return 1 ;;
	esac
	[ "${#1}" -eq 40 ]
}

tree_digest() {
	local dir="$1"
	[ -d "$dir" ] || die "no release directory at $dir"
	(
		cd "$dir"
		find . -type f -print0 | LC_ALL=C sort -z | xargs -0 "${SHA256[@]}"
		find . -type l | LC_ALL=C sort | while IFS= read -r link; do
			printf 'link %s -> %s\n' "$link" "$(readlink "$link")"
		done
	) | "${SHA256[@]}" | cut -d' ' -f1
}

link_target() {
	[ -L "$1" ] || return 0
	readlink "$1"
}

repoint() {
	local link="$1" target="$2"
	ln -sfn "$target" "$link.new"
	perl -e 'rename($ARGV[0], $ARGV[1]) or die "rename: $!\n"' "$link.new" "$link"
}

restart_units() {
	local unit
	for unit in "${UNITS[@]}"; do
		say "restarting $unit"
		systemctl_as_deploy restart "$unit" || return 1
	done
}

# A LiveView colocated folder whose module moved to another app still sits in
# this app's manifest, so esbuild cannot resolve it: the folder goes, and its
# app compiles cold to rewrite the manifest.
prune_moved_colocated() {
	local colocated=_build/prod/phoenix-colocated app_dir app module_dir module
	local stale_apps=()
	for app_dir in "$colocated"/*/; do
		app=$(basename "$app_dir")
		[ -d "_build/prod/lib/$app/ebin" ] || continue
		for module_dir in "$app_dir"*/; do
			module=$(basename "$module_dir")
			[ -d "$module_dir" ] && [ "$module" != node_modules ] || continue
			if [ ! -e "_build/prod/lib/$app/ebin/Elixir.$module.beam" ]; then
				rm -rf "$module_dir"
				stale_apps+=("$app")
			fi
		done
	done
	[ ${#stale_apps[@]} -gt 0 ] || return 0
	for app in $(printf '%s\n' "${stale_apps[@]}" | sort -u); do
		say "colocated assets moved out of $app; compiling it cold"
		rm -rf "_build/prod/lib/$app"
	done
	mix compile >&2
}

in_build_slice() {
	[ -d "${LAGRANGE_CGROUP_ROOT:-/sys/fs/cgroup}/$PRODUCT.slice/$PRODUCT-build.slice" ] || return 0
	grep -qF "/$PRODUCT-build.slice/" "${LAGRANGE_SELF_CGROUP:-/proc/self/cgroup}"
}

build_gateway() {
	local id work
	id="$(gateway_id .)" || return 0
	[ ! -x "$GATEWAY_ROOT/$id/bin/ex_sandbox_gateway" ] || return 0
	if [ ! -w "$GATEWAY_ROOT" ]; then
		say "$GATEWAY_ROOT is not writable; gateway release $id not built (converge the host with --tags gateway)"
		return 0
	fi
	work="$(mktemp -d)"
	cp -a deps/ex_sandbox/. "$work/"
	rm -rf -- "$GATEWAY_ROOT/.$id.tmp"
	(cd "$work" && mix deps.get --only prod >&2 && mix release ex_sandbox_gateway --overwrite --path "$GATEWAY_ROOT/.$id.tmp" >&2)
	rm -rf -- "$work"
	if ! smoke_gateway "$GATEWAY_ROOT/.$id.tmp"; then
		rm -rf -- "$GATEWAY_ROOT/.$id.tmp"
		say "gateway release $id cannot start a sandbox node; not installed"
		return 0
	fi
	if ! record_wire "$GATEWAY_ROOT/.$id.tmp" versions; then
		rm -rf -- "$GATEWAY_ROOT/.$id.tmp"
		say "gateway release $id names no wire versions it can be read for; not installed"
		return 0
	fi
	mv -- "$GATEWAY_ROOT/.$id.tmp" "$GATEWAY_ROOT/$id"
	say "gateway release $id built"
}

smoke_gateway() {
	local rel="$1" erts
	erts="$(echo "$rel"/erts-*)"
	"$rel/bin/ex_sandbox_gateway" eval ':crypto.strong_rand_bytes(1)' >&2 &&
		ROOTDIR="$rel" BINDIR="$erts/bin" EMU=beam PROGNAME=erl \
			"$erts/bin/erlexec" -noshell -eval 'halt().' >&2
}

# GATEWAY_WIRE: the versions REL's ex_sandbox names through Protocol.FUN/0, read from its
# ebin, since a product release's eval would run its runtime config (deployment/FR-222).
# A release without ex_sandbox, or one whose Protocol lacks FUN, records nothing.
record_wire() {
	local rel="$1" fun="$2" ebin versions
	ebin="$(find "$rel/lib" -maxdepth 2 -type d -path '*/ex_sandbox-[0-9]*/ebin' 2>/dev/null | head -n 1)"
	[ -n "$ebin" ] || return 0
	versions="$(elixir -pa "$ebin" -e '
		[fun] = System.argv()
		protocol = ExSandbox.Gateway.Protocol
		fun = String.to_atom(fun)
		if Code.ensure_loaded?(protocol) and function_exported?(protocol, fun, 0),
			do: protocol |> apply(fun, []) |> List.wrap() |> Enum.join(" ") |> IO.puts()
	' "$fun")" || return 1
	[ -z "$versions" ] || printf '%s\n' "$versions" >"$rel/GATEWAY_WIRE"
}

write_sbom() {
	local rel="$1" recurse=()
	grep -q apps_path mix.exs && recurse=(--recurse)
	if ! mix help sbom.cyclonedx >/dev/null 2>&1; then
		say "the product does not depend on sbom; $rel has no bom.json"
		return 0
	fi
	mix "do" eval 'Enum.each([:inets, :ssl, :ssh], &Mix.ensure_application!/1)' + \
		sbom.cyclonedx ${recurse[@]+"${recurse[@]}"} --force --no-enhance-metadata --no-vulnerabilities --output "$rel/bom.json" >&2 ||
		say "the SBOM could not be written; $rel has no bom.json"
}

ship_role_packages() {
	local rel="$1" packages roles pkg
	packages="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
	for roles in "$packages"/*/priv/ansible/roles; do
		[ -d "$roles" ] || continue
		pkg="$(basename -- "$(dirname -- "$(dirname -- "$(dirname -- "$roles")")")")"
		mkdir -p "$rel/packages/$pkg"
		tar -C "$packages/$pkg" --exclude '.collections*' -cf - priv | tar -C "$rel/packages/$pkg" -xf -
	done
	if [ -f "$packages/../services.env" ]; then
		mkdir -p "$rel/deps/lagrange"
		cp -a "$packages/../services.env" "$rel/deps/lagrange/services.env"
	else
		say "WARNING: no services.env beside $packages; the release's playbook reads its pins from LAGRANGE_SERVICES_FILE only"
	fi
	[ ! -f services.env ] || cp -a services.env "$rel/services.env"
}

cmd_build() {
	local sha="$1" staged tmp commit
	valid_sha "$sha" || die "not a full commit id: $sha"
	in_build_slice || die "this host has $PRODUCT-build.slice and the build runs outside it, beside the tenant sandboxes; build through ops/host/deploy.sh or the $PRODUCT-build runner"
	[ -f mix.exs ] || die "run build from the checkout's root"
	commit="$(git rev-parse HEAD)"
	[ "$commit" = "$sha" ] || die "the checkout is at $commit, not $sha; refusing to build another tree"

	staged="$RELEASES/$sha"
	tmp="$RELEASES/.$sha.tmp"
	rm -rf -- "$tmp"

	export MIX_ENV=prod LAGRANGE_RELEASE_COMMIT="$sha"
	if [ "$(cat "$staged/COMMIT" 2>/dev/null)" = "$sha" ]; then
		say "$sha is already built at $staged"
		build_gateway
		tree_digest "$staged"
		return
	fi
	mix deps.get --only prod >&2
	mix compile >&2
	prune_moved_colocated
	for app in ${ASSET_APPS//,/ }; do
		mix "do" --app "$app" assets.setup >&2
		mix "do" --app "$app" assets.deploy >&2
	done
	mix release "$RELEASE_NAME" --overwrite --path "$tmp" >&2

	[ -x "$tmp/bin/$RELEASE_NAME" ] || die "the release assembled no executable"
	record_wire "$tmp" client_version || die "the release's gateway wire version cannot be read from its ex_sandbox"
	write_sbom "$tmp"
	mkdir -p "$tmp/ops"
	cp -a ops/ansible ops/host "$tmp/ops/"
	# A guest's site is the owner's to write (deployment/FR-203), so it may have no ops/caddy.
	[ ! -d ops/caddy ] || cp -a ops/caddy "$tmp/ops/"
	ship_role_packages "$tmp"
	cp -a mise.toml "$tmp/"
	[ "$(cat "$tmp/COMMIT")" = "$sha" ] || die "the release names $(cat "$tmp/COMMIT"), not $sha"

	rm -rf -- "$staged"
	mv -- "$tmp" "$staged"
	build_gateway
	cmd_prune_staged
	tree_digest "$staged"
}

seal() {
	local sha="$1" want="$2" staged target tmp got
	valid_sha "$sha" || die "not a full commit id: $sha"
	[ -n "$want" ] || die "no digest from the build stage; refusing an unsealed release"

	staged="$RELEASES/$sha"
	target="$DEPLOYED/$sha"
	tmp="$DEPLOYED/.$sha.tmp"

	if [ ! -d "$target" ]; then
		[ -d "$staged" ] || die "the build stage left no release at $staged"
		rm -rf -- "$tmp"
		cp -a -- "$staged" "$tmp"
		got="$(tree_digest "$tmp")"
		if [ "$got" != "$want" ]; then
			rm -rf -- "$tmp"
			die "$staged changed after it was built (digest $got, built $want); not deploying"
		fi
		mv -- "$tmp" "$target"
	else
		got="$(tree_digest "$target")"
		[ "$got" = "$want" ] || die "$target differs from the build (digest $got, built $want)"
	fi

	[ "$(cat "$target/COMMIT" 2>/dev/null)" = "$sha" ] || die "$target does not name $sha as its commit"
}

active() {
	systemctl_query is-active --quiet "$1" >/dev/null
}

serving_slot() {
	local cur slot
	cur="$(link_target "$CURRENT")"
	for slot in "${SLOTS[@]}"; do
		if active "$PRODUCT@$slot.service" && [ "$(link_target "$DEPLOYED/slot-$slot")" = "$cur" ]; then
			echo "$slot"
			return 0
		fi
	done
	for slot in "${SLOTS[@]}"; do
		if active "$PRODUCT@$slot.service"; then
			echo "$slot"
			return 0
		fi
	done
}

slot_port() {
	sed -n "s/^$2=//p" "$SLOT_ENV/slot-$1.env"
}

slot_answers() {
	local slot="$1" code ask
	if [ -n "${LAGRANGE_SLOT_HEALTH:-}" ]; then
		"$LAGRANGE_SLOT_HEALTH" "$slot"
		return
	fi
	code="$(curl -s -o /dev/null --max-time 2 -w '%{http_code}' \
		"http://127.0.0.1:$(slot_port "$slot" PORT)/_lagrange/serving")" || return 1
	[ "$code" = 200 ] ||
		code="$(curl -s -o /dev/null --max-time 2 -w '%{http_code}' \
			"http://127.0.0.1:$(slot_port "$slot" PORT)/_axonn/serving")" || return 1
	[ "$code" = 200 ] || return 1
	ask="$(slot_port "$slot" READY_ASK)"
	[ -n "$ask" ] || return 0
	code="$(curl -s -o /dev/null --max-time 2 -w '%{http_code}' \
		"http://127.0.0.1:$(slot_port "$slot" INTERNAL_PORT)$ask")" || return 1
	case "$code" in [234]??) return 0 ;; esac
	return 1
}

edge_asks() {
	local code
	code="$(curl -s -o /dev/null --max-time 2 -w '%{http_code}' \
		"$EDGE_ASK/internal/tls/authorize?domain=readiness.invalid")" || return 1
	case "$code" in [234]??) return 0 ;; esac
	return 1
}

wait_healthy() {
	local slot="$1" waited=0
	until slot_answers "$slot"; do
		[ "$waited" -lt "$HEALTH_WINDOW" ] || return 1
		sleep 1
		waited=$((waited + 1))
	done
}

settle_draining() {
	local unit="$PRODUCT@$1.service" state
	state="$(systemctl_query is-active "$unit" || true)"
	case "$state" in
	inactive | failed | unknown | '') return 0 ;;
	esac
	say "$unit is $state; waiting for it to stop"
	systemctl_as_deploy stop "$unit"
}

mark_deploy() {
	if : 2>/dev/null >"$MARKER"; then
		trap 'rm -f -- "$MARKER"' EXIT
	else
		say "WARNING: cannot write the deploy marker $MARKER, so the host's alerts are not held during this deploy"
	fi
}

gateway_serves() {
	local rel="$1" why
	active "$GATEWAY_UNIT" || return 0
	why="$(gateway_compatible "$rel" "$GATEWAY_ROOT/current")" ||
		die "$(basename -- "$rel") $why ($(link_target "$GATEWAY_ROOT/current")); nothing is switched; run the gateway step (mix host.gateway) first"
}

probe_sandbox() {
	local idle="$1" old="$2" other="$3" sha="$4"
	systemctl_query cat "$PRODUCT-probe@.service" >/dev/null 2>&1 || return 0
	say "probing a sandbox launch from slot $idle"
	systemctl_as_deploy start "$PRODUCT-probe@$idle.service" && return 0
	if [ -n "$old" ] && systemctl_as_deploy start "$PRODUCT-probe@$other.service"; then
		say "slot $idle failed the probe and $old passed; probing slot $idle again"
		systemctl_as_deploy start "$PRODUCT-probe@$idle.service" && return 0
		die "$sha cannot launch a sandbox and $old can; not switching (journalctl -u $PRODUCT-probe@$idle.service)"
	fi
	printf 'degraded\n' >"${LAGRANGE_DEPLOY_OUTCOME:-/run/$RELEASE_NAME/deploy.outcome}" 2>/dev/null || true
	say "WARNING: no release launches a sandbox on this host, so tenant sandboxes are down; the host is at fault, not this release (journalctl -u $PRODUCT-probe@$idle.service); switching anyway"
}

backup_before_setup() {
	local sha="$1" old="$2" unit="$PRODUCT-backup-before-setup.service"
	if ! systemctl_query cat "$unit" >/dev/null 2>&1; then
		say "$unit is not installed, so backups are off or this host is fresh; setup runs with no backup"
		return 0
	fi
	say "backing up before setup"
	systemctl_as_deploy start "$unit" && return 0
	unit_tail "$unit"
	die "backup before setup of $sha failed (journalctl -u $unit); ${old:-nothing} is still serving"
}

switch_to() {
	local sha="$1" mode="$2" old serving idle other legacy=""
	mark_deploy
	old="$(link_target "$CURRENT")"
	serving="$(serving_slot)"
	if [ -n "$serving" ]; then
		other="$serving"
	elif active "$LEGACY"; then
		legacy=1
		other=a
	else
		other=b
	fi
	if [ "$other" = a ]; then idle=b; else idle=a; fi

	settle_draining "$idle"
	repoint "$DEPLOYED/slot-$idle" "$sha"

	if [ "$mode" = activate ]; then
		if [ -z "$serving" ] && [ -n "$old" ]; then
			repoint "$DEPLOYED/slot-$other" "$old"
		fi
		probe_sandbox "$idle" "$old" "$other" "$sha"
		backup_before_setup "$sha" "$old"
		say "setup from slot $idle"
		systemctl_as_deploy start "$PRODUCT-setup@$idle.service" || {
			unit_tail "$PRODUCT-setup@$idle.service"
			die "setup of $sha failed (journalctl -u $PRODUCT-setup@$idle.service); ${old:-nothing} is still serving"
		}
	fi

	say "starting slot $idle on $sha"
	if ! systemctl_as_deploy start "$PRODUCT@$idle.service" || ! wait_healthy "$idle"; then
		systemctl_as_deploy stop "$PRODUCT@$idle.service" || true
		die "deploy of $sha failed: slot $idle did not answer within ${HEALTH_WINDOW}s; ${old:-nothing} is still serving"
	fi
	sleep "$EDGE_SETTLE"

	if [ -n "$serving" ]; then
		say "slot $idle answers; draining slot $serving"
		systemctl_as_deploy stop --no-block "$PRODUCT@$serving.service"
		systemctl_as_deploy disable "$PRODUCT@$serving.service"
	elif [ -n "$legacy" ]; then
		say "slot $idle answers; loading the edge's slot upstreams"
		systemctl_as_deploy reload caddy.service
		sleep "$EDGE_SETTLE"
		[ -z "$EDGE_ASK" ] || edge_asks ||
			say "WARNING: the edge's ask site ($EDGE_ASK) does not answer after the reload, so no new hostname gets a certificate; check LAGRANGE_ASK_UPSTREAM in /etc/caddy/caddy.env and reload caddy"
		say "draining $LEGACY"
		systemctl_as_deploy stop --no-block "$LEGACY"
		systemctl_as_deploy disable "$LEGACY"
	fi
	systemctl_as_deploy enable "$PRODUCT@$idle.service"

	if [ "$old" != "$sha" ]; then
		[ -z "$old" ] || repoint "$PREVIOUS" "$old"
		repoint "$CURRENT" "$sha"
	fi
	say "current -> $sha in slot $idle (previous: ${old:-none})"
}

activate_in_place() {
	local sha="$1" old slot
	mark_deploy
	old="$(link_target "$CURRENT")"
	backup_before_setup "$sha" "$old"
	for slot in "${SLOTS[@]}"; do
		systemctl_as_deploy stop "$PRODUCT@$slot.service"
		systemctl_as_deploy disable "$PRODUCT@$slot.service"
	done
	systemctl_as_deploy enable "$LEGACY"
	if [ "$old" = "$sha" ]; then
		say "$sha is already current; restarting"
	else
		[ -z "$old" ] || repoint "$PREVIOUS" "$old"
		repoint "$CURRENT" "$sha"
		say "current -> $sha (previous: ${old:-none})"
	fi

	restart_units && return 0

	say "$sha did not become ready"
	if [ -z "$old" ] || [ "$old" = "$sha" ]; then
		die "no previous release to restore"
	fi
	repoint "$CURRENT" "$old"
	say "current -> $old (restored)"
	restart_units || die "the restored release $old did not become ready either"
	die "deploy of $sha failed; $old is serving again"
}

cmd_activate() {
	local mode=switch
	case "${1:-}" in
	--no-start | --in-place)
		mode="${1#--}"
		shift
		;;
	esac
	seal "${1:-}" "${2:-}"
	[ "$mode" = no-start ] || gateway_serves "$DEPLOYED/$1"

	case "$mode" in
	no-start)
		[ -z "$(serving_slot)" ] || die "a slot is serving; --no-start is for a first install"
		repoint "$DEPLOYED/slot-a" "$1"
		repoint "$CURRENT" "$1"
		say "current -> $1 in slot a; nothing started (--no-start)"
		;;
	in-place) activate_in_place "$1" ;;
	switch) switch_to "$1" activate ;;
	esac
	say "deployed $1"
	cmd_prune_deployed
}

cmd_rollback() {
	local prev
	prev="$(link_target "$PREVIOUS")"
	[ -n "$prev" ] || die "no previous release recorded"
	[ -d "$DEPLOYED/$prev" ] || die "the previous release $prev is gone"
	gateway_serves "$DEPLOYED/$prev"
	switch_to "$prev" rollback
	say "rolled back to $prev"
}

cmd_internal_port() {
	local slot
	slot="$(serving_slot)"
	if [ -z "$slot" ]; then
		active "$LEGACY" || die "no release slot is serving"
		slot=a
	fi
	slot_port "$slot" INTERNAL_PORT
}

prune_dir() {
	local dir="$1" keep="$2" pinned=" " link entry
	[ -d "$dir" ] || return 0
	for link in "$CURRENT" "$PREVIOUS" "$DEPLOYED"/slot-*; do
		[ -L "$link" ] && pinned+="$(basename -- "$(readlink -f "$link")") "
	done
	# shellcheck disable=SC2012
	ls -1t -- "$dir" | while IFS= read -r entry; do
		[ -d "$dir/$entry" ] && [ ! -L "$dir/$entry" ] || continue
		case "$entry" in .*) continue ;; esac
		case "$pinned" in *" $entry "*) continue ;; esac
		if [ "$keep" -gt 0 ]; then
			keep=$((keep - 1))
			continue
		fi
		say "pruning $dir/$entry"
		rm -rf -- "${dir:?}/$entry" 2>/dev/null ||
			say "WARNING: $(id -un) cannot remove $dir/$entry (owned by $(stat -c %U -- "$dir/$entry")); left in place"
	done
}

cmd_prune_staged() { prune_dir "$RELEASES" "$KEEP_STAGED"; }
cmd_prune_deployed() { prune_dir "$DEPLOYED" "$KEEP"; }

case "${1:-}" in
build) cmd_build "${2:-}" ;;
activate)
	shift
	cmd_activate "$@"
	;;
rollback) cmd_rollback ;;
internal-port) cmd_internal_port ;;
prune)
	cmd_prune_staged
	cmd_prune_deployed
	;;
digest) tree_digest "${2:-}" ;;
sbom) write_sbom "${2:-.}" ;;
*)
	sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
	exit 2
	;;
esac
