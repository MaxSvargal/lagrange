#!/usr/bin/env bash
set -euo pipefail

: "${MIX_EXS_BASE64:?}" "${MIX_LOCK_BASE64:?}" "${ERLANG:?}" "${ELIXIR:?}" "${DEST:?}" "${INPUTS:?}"

BUNDLERS="mix run --no-start --no-compile -e 'Application.put_env(:esbuild, :version, \"0.25.4\"); Application.put_env(:esbuild, :path, \"/workspace/bin/esbuild\"); Esbuild.install()' && mix run --no-start --no-compile -e 'Application.put_env(:tailwind, :version, \"4.1.12\"); Application.put_env(:tailwind, :path, \"/workspace/bin/tailwind\"); Tailwind.install()'"

stage="$DEST.new.$$"
old="$DEST.old.$$"
rm -rf -- "$stage"
install -d -m 0755 -- "$stage"
printf '%s' "$MIX_EXS_BASE64" | base64 -d >"$stage/mix.exs"
printf '%s' "$MIX_LOCK_BASE64" | base64 -d >"$stage/mix.lock"

binds=()
for root in /usr /lib /lib64 /bin /sbin /etc; do
	[ -e "$root" ] && binds+=(--ro-bind "$root" "$root")
done
# /etc/resolv.conf links into it where systemd-resolved runs.
[ -d /run/systemd/resolve ] && binds+=(--ro-bind /run/systemd/resolve /run/systemd/resolve)
binds+=(--ro-bind "$ERLANG" "$ERLANG" --ro-bind "$ELIXIR" "$ELIXIR")

mix_home=""
for root in "$ERLANG" "$ELIXIR"; do
	[ -d "$root/.mix" ] && mix_home="$root/.mix" && break
done
setup=""
if [ -z "$mix_home" ]; then
	mix_home=/workspace/.mix
	setup="mix local.hex --force && mix local.rebar --force && "
fi

if ! bwrap "${binds[@]}" \
	--bind "$stage" /workspace --chdir /workspace \
	--dev /dev --proc /proc --tmpfs /tmp \
	--die-with-parent \
	--clearenv \
	--setenv PATH "$ELIXIR/bin:$ERLANG/bin:/usr/bin:/bin" \
	--setenv HOME /workspace \
	--setenv LANG C.UTF-8 \
	--setenv MIX_ENV dev \
	--setenv MIX_HOME "$mix_home" \
	--setenv HEX_HOME /workspace/.hex \
	-- sh -c "${setup}mix deps.get && mix deps.compile && MIX_ENV=test mix deps.compile && MIX_ENV=prod mix deps.compile && $BUNDLERS"; then
	rm -rf -- "$stage"
	printf 'the prebuilt set did not build; %s is unchanged\n' "$DEST" >&2
	exit 1
fi

[ -z "${RESOLVED_LOCK:-}" ] || cp -- "$stage/mix.lock" "$RESOLVED_LOCK"

if ! cmp -s -- "$stage/mix.lock" <(printf '%s' "$MIX_LOCK_BASE64" | base64 -d); then
	diff -- <(printf '%s' "$MIX_LOCK_BASE64" | base64 -d) "$stage/mix.lock" >&2 || true
	rm -rf -- "$stage"
	printf 'mix deps.get rewrote the prebuilt lock; %s is unchanged\n' "$DEST" >&2
	exit 1
fi

find "$stage" -mindepth 1 -maxdepth 1 ! -name mix.lock ! -name deps ! -name _build ! -name bin \
	-exec rm -rf -- {} +
rm -rf -- "$stage"/_build/{dev,test,prod}/lib/lagrange_sandbox_prewarm
printf '%s\n' "$INPUTS" >"$stage/.inputs"
cksum <"$stage/mix.lock" >"$stage/.complete"

chown -R root:root -- "$stage"
chmod -R u=rwX,go=rX -- "$stage"

[ -e "$DEST" ] && mv -- "$DEST" "$old"
mv -- "$stage" "$DEST"
rm -rf -- "$old"
