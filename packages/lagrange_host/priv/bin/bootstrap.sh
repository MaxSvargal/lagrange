#!/usr/bin/env bash
#
# Take a freshly delivered host to the point where the playbook can run. Runs on
# the workstation: the new admin account is proven over a fresh SSH session
# before the playbook may touch sshd_config (deployment/FR-013).
#
# Usage:
#   packages/lagrange_host/priv/bin/bootstrap.sh [--root DIR] [--limit NAME] 130.17.18.224
#   ADMIN_USER=admin ADMIN_KEY=~/.ssh/id_ed25519.pub packages/lagrange_host/priv/bin/bootstrap.sh <host>
#
# DIR is the product checkout, whose ops/host.exs names `release` and `playbook`;
# without --root it is $LAGRANGE_PRODUCT_ROOT, or the git checkout holding the
# working directory. The playbook runs on the host from its own directory, so its
# ansible.cfg supplies the inventory, limited to NAME, the host's inventory name
# (default `platform`), which must match exactly one host.
#
# A loop host (`kind: :loop_host`) has no release and is converged from the
# workstation: the account made from root is the inventory's `ansible_user` (the
# loop owner) unless ADMIN_USER names one, and once it is proven the script runs
# `mix host.converge` in DIR (deployment/FR-247).
set -euo pipefail

REPO_ROOT="${LAGRANGE_PRODUCT_ROOT:-${LAGRANGE_REPO_ROOT:-}}"
LIMIT=platform
while [ $# -gt 1 ]; do
	case "$1" in
	--root) REPO_ROOT="$2" ;;
	--limit) LIMIT="$2" ;;
	*) break ;;
	esac
	shift 2
done
HOST="${1:-}"
REPO_ROOT="${REPO_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
FRAMEWORK_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../../.." && pwd)"
HOST_EXS="$REPO_ROOT/ops/host.exs"
[ -f "$HOST_EXS" ] || {
	printf 'bootstrap: no %s; pass --root DIR\n' "$HOST_EXS" >&2
	exit 2
}
RELEASE="$(sed -n 's/.*release: *"\([^"]*\)".*/\1/p' "$HOST_EXS" | head -n 1)"
LOOP_HOST=0
grep -q 'kind: *:loop_host' "$HOST_EXS" && LOOP_HOST=1
PLAYBOOK="$(sed -n 's/.*playbook: *"\([^"]*\)".*/\1/p' "$HOST_EXS" | head -n 1)"
PLAYBOOK="${PLAYBOOK:-ops/ansible/site.yml}"
ROLES="$(sed -n 's/.*roles: *"\([^"]*\)".*/\1/p' "$HOST_EXS" | head -n 1)"
ROLES="${ROLES:-ops/ansible/roles}"
REMOTE_DIR="$RELEASE-host"
PRODUCT_ENV="${LAGRANGE_PRODUCT_ENV:-$REPO_ROOT/ops/host/product.env}"
INVENTORY="$REPO_ROOT/$(sed -n 's/.*inventory: *"\([^"]*\)".*/\1/p' "$HOST_EXS" | head -n 1)"
[ "$INVENTORY" != "$REPO_ROOT/" ] || INVENTORY="$REPO_ROOT/ops/ansible/inventory/hosts.yml"
if [ "$LOOP_HOST" -eq 1 ]; then
	ADMIN_USER="${ADMIN_USER:-$(sed -n 's/^ *ansible_user: *\([A-Za-z0-9_.-]*\).*/\1/p' "$INVENTORY" 2>/dev/null | head -n 1)}"
fi
ADMIN_USER="${ADMIN_USER:-$(sed -n 's/^LAGRANGE_ADMIN_USER=//p' "$PRODUCT_ENV" 2>/dev/null | tail -n 1)}"
ADMIN_KEY="${ADMIN_KEY:-$HOME/.ssh/id_ed25519.pub}"
ROOT_LOGIN="${ROOT_LOGIN:-root}"

if [ -z "$HOST" ] || { [ -z "$RELEASE" ] && [ "$LOOP_HOST" -eq 0 ]; }; then
	printf 'usage: %s [--root DIR] [--limit NAME] <host-or-ip>, DIR/ops/host.exs naming a release\n' "$0" >&2
	exit 2
fi

step() { printf '\n== %s\n' "$*"; }
die() {
	printf 'bootstrap: %s\n' "$*" >&2
	exit 1
}

[ -n "$ADMIN_USER" ] || die "no admin account named: set ADMIN_USER=, LAGRANGE_ADMIN_USER in $PRODUCT_ENV, or a loop host's ansible_user"
[ -f "$ADMIN_KEY" ] || die "no public key at $ADMIN_KEY (set ADMIN_KEY=)"
case "$(cat -- "$ADMIN_KEY")" in
ssh-* | ecdsa-* | sk-*) : ;;
*) die "$ADMIN_KEY does not look like a public key" ;;
esac
# A private key here would be published to the host's authorized_keys.
if grep -q 'PRIVATE KEY' -- "$ADMIN_KEY"; then
	die "$ADMIN_KEY is a PRIVATE key - pass the .pub"
fi

PUBKEY="$(cat -- "$ADMIN_KEY")"
readonly PUBKEY

# ---------------------------------------------------------------------------
# 1. Can we still get in as root?
# ---------------------------------------------------------------------------

step "checking root access to $HOST"
if ssh -o BatchMode=yes -o ConnectTimeout=10 "$ROOT_LOGIN@$HOST" true 2>/dev/null; then
	printf '  ok    root@%s reachable by key\n' "$HOST"
	ROOT_OK=1
else
	printf '  note  root@%s not reachable by key\n' "$HOST"
	ROOT_OK=0
fi

# ---------------------------------------------------------------------------
# 2. Admin account; a re-run rewrites its sudo rule rather than appending.
# ---------------------------------------------------------------------------

if [ "$ROOT_OK" -eq 1 ]; then
	step "creating admin account $ADMIN_USER"
	ssh -o BatchMode=yes "$ROOT_LOGIN@$HOST" \
		"ADMIN_USER=$(printf '%q' "$ADMIN_USER") PUBKEY=$(printf '%q' "$PUBKEY") bash -s" <<'REMOTE'
set -euo pipefail

if ! id "$ADMIN_USER" >/dev/null 2>&1; then
	adduser --disabled-password --gecos "" "$ADMIN_USER" >/dev/null
	echo "  created $ADMIN_USER"
else
	echo "  $ADMIN_USER exists"
fi

install -d -m 0700 -o "$ADMIN_USER" -g "$ADMIN_USER" "/home/$ADMIN_USER/.ssh"
touch "/home/$ADMIN_USER/.ssh/authorized_keys"
if ! grep -qxF "$PUBKEY" "/home/$ADMIN_USER/.ssh/authorized_keys"; then
	printf '%s\n' "$PUBKEY" >>"/home/$ADMIN_USER/.ssh/authorized_keys"
	echo "  key added"
else
	echo "  key already present"
fi
chown "$ADMIN_USER:$ADMIN_USER" "/home/$ADMIN_USER/.ssh/authorized_keys"
chmod 0600 "/home/$ADMIN_USER/.ssh/authorized_keys"

# NOPASSWD: the account has no password. Checked with visudo -c, since an
# invalid file in /etc/sudoers.d breaks sudo for every user.
tmp="$(mktemp)"
printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$ADMIN_USER" >"$tmp"
chmod 0440 "$tmp"
visudo -c -f "$tmp" >/dev/null
install -m 0440 -o root -g root "$tmp" "/etc/sudoers.d/90-$ADMIN_USER"
rm -f "$tmp"
echo "  sudoers rule installed"
REMOTE
else
	step "skipping admin creation - no root access; assuming $ADMIN_USER exists"
fi

# ---------------------------------------------------------------------------
# 3. A new connection as the admin account, running sudo.
# ---------------------------------------------------------------------------

step "proving $ADMIN_USER can log in and escalate"
if ssh -o BatchMode=yes -o ConnectTimeout=10 "$ADMIN_USER@$HOST" 'sudo -n true' 2>/dev/null; then
	printf '  ok    %s@%s authenticated by key and ran sudo -n true\n' "$ADMIN_USER" "$HOST"
else
	die "$ADMIN_USER@$HOST could not authenticate and escalate.
     Refusing to continue: the playbook would disable root SSH next, and the
     host would then have no working administrative login at all."
fi

# A loop host converges from the workstation, with the account just proven.
if [ "$LOOP_HOST" -eq 1 ]; then
	step "converging the loop host from $REPO_ROOT"
	cd -- "$REPO_ROOT"
	exec mix host.converge
fi

# ---------------------------------------------------------------------------
# 4. Ship the host files and converge. Only now is the flag set.
# ---------------------------------------------------------------------------

step "copying the playbook and the files its roles place"
ssh -o BatchMode=yes "$ADMIN_USER@$HOST" "mkdir -p ~/$REMOTE_DIR/deps/lagrange"
product_paths=()
for path in "$(dirname -- "$PLAYBOOK")" "$ROLES" ops/host ops/caddy mise.toml services.env docker/sandbox-prewarm; do
	[ -e "$REPO_ROOT/$path" ] && product_paths+=("$path")
done
(cd -- "$REPO_ROOT" && rsync -az --relative --delete \
	--exclude '.collections' --exclude '.ansible' \
	"${product_paths[@]}" "$ADMIN_USER@$HOST:$REMOTE_DIR/")
framework_paths=(packages/lagrange_host/priv)
roles_path="\$HOME/$REMOTE_DIR/$ROLES"
for roles in "$FRAMEWORK_ROOT"/packages/*/priv/ansible/roles; do
	package="${roles#"$FRAMEWORK_ROOT"/}"
	package="${package%/priv/ansible/roles}"
	[ "$package" = packages/lagrange_host ] || framework_paths+=("$package/priv")
done
for package in "${framework_paths[@]}"; do
	roles_path="$roles_path:\$HOME/$REMOTE_DIR/$package/ansible/roles"
done
(cd -- "$FRAMEWORK_ROOT" && rsync -az --relative --delete \
	--exclude '.collections' --exclude 'node_modules' \
	"${framework_paths[@]}" "$ADMIN_USER@$HOST:$REMOTE_DIR/")
if [ -f "$FRAMEWORK_ROOT/services.env" ]; then
	rsync -az "$FRAMEWORK_ROOT/services.env" "$ADMIN_USER@$HOST:$REMOTE_DIR/deps/lagrange/services.env"
else
	printf '  WARNING: no services.env in %s; the playbook reads its pins from LAGRANGE_SERVICES_FILE only\n' "$FRAMEWORK_ROOT" >&2
fi
printf '  ok    %s and the files the roles place\n' "${product_paths[*]}"

PLAY_DIR="$REMOTE_DIR/$(dirname -- "$PLAYBOOK")"

step "installing the pinned Ansible"
. "$FRAMEWORK_ROOT/packages/lagrange_host/priv/bin/pins.sh" || die "no ANSIBLE_CORE pin"
ssh -o BatchMode=yes -t "$ADMIN_USER@$HOST" \
	"sudo apt-get install -y pipx >/dev/null && sudo PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install --force ansible-core==$ANSIBLE_CORE >/dev/null && cd $PLAY_DIR && sudo ansible-galaxy collection install -r requirements.yml -p .collections >/dev/null"

PLAY="cd $PLAY_DIR && sudo ANSIBLE_ROLES_PATH=$roles_path LAGRANGE_PRODUCT=$RELEASE LAGRANGE_REPO_ROOT=\$HOME/$REMOTE_DIR ansible-playbook --limit $(printf '%q' "$LIMIT") --connection=local $(basename -- "$PLAYBOOK") -e lagrange_repo_root=\$HOME/$REMOTE_DIR"

listed="$(ssh -o BatchMode=yes "$ADMIN_USER@$HOST" "$PLAY --list-hosts" 2>&1)" || die "the playbook does not load: $listed"
matched="$(sed -n 's/^ *hosts (\([0-9]*\)):.*/\1/p' <<<"$listed" | head -n 1)"
[ "${matched:-0}" = 1 ] ||
	die "the playbook matches ${matched:-0} hosts under --limit $LIMIT, not one; pass --limit with this host's inventory name"

step "running the playbook (apply)"
ssh -o BatchMode=yes -t "$ADMIN_USER@$HOST" \
	"$PLAY -e lagrange_admin_verified=true -e lagrange_restart_services=false"

# A second run must report no change (FR-033/S2).
step "re-running the playbook in check mode (FR-033/S2: twice is the same as once)"
ssh -o BatchMode=yes -t "$ADMIN_USER@$HOST" \
	"$PLAY -e lagrange_admin_verified=true --check --diff"

printf '\nbootstrap: host converged and idempotency proven.\n'
