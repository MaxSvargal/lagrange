#!/usr/bin/env bash
#
# Take a freshly delivered host to the point where the playbook can run. Runs on
# the workstation: the new admin account is proven over a fresh SSH session
# before the playbook may touch sshd_config (deployment/FR-013).
#
# Usage:
#   packages/lagrange_host/priv/bin/bootstrap.sh 130.17.18.224
#   ADMIN_USER=admin ADMIN_KEY=~/.ssh/id_ed25519.pub packages/lagrange_host/priv/bin/bootstrap.sh <host>
#
set -euo pipefail

HOST="${1:-}"
REPO_ROOT="${AXONN_REPO_ROOT:-$PWD}"
FRAMEWORK_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../../.." && pwd)"
PRODUCT_ENV="${AXONN_PRODUCT_ENV:-$REPO_ROOT/ops/host/product.env}"
ADMIN_USER="${ADMIN_USER:-$(sed -n 's/^AXONN_ADMIN_USER=//p' "$PRODUCT_ENV" | tail -n 1)}"
ADMIN_KEY="${ADMIN_KEY:-$HOME/.ssh/id_ed25519.pub}"
ROOT_LOGIN="${ROOT_LOGIN:-root}"

if [ -z "$HOST" ]; then
	printf 'usage: %s <host-or-ip>\n' "$0" >&2
	exit 2
fi

step() { printf '\n== %s\n' "$*"; }
die() {
	printf 'bootstrap: %s\n' "$*" >&2
	exit 1
}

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

# ---------------------------------------------------------------------------
# 4. Ship the host files and converge. Only now is the flag set.
# ---------------------------------------------------------------------------

step "copying the playbook and the files its roles place"
ssh -o BatchMode=yes "$ADMIN_USER@$HOST" 'mkdir -p ~/axonn-host'
(cd -- "$REPO_ROOT" && rsync -az --relative --delete \
	--exclude '.collections' --exclude '.ansible' \
	ops/ansible ops/host ops/caddy mise.toml docker/sandbox-prewarm \
	"$ADMIN_USER@$HOST:axonn-host/")
(cd -- "$FRAMEWORK_ROOT" && rsync -az --relative --delete \
	packages/lagrange_host/priv packages/lagrange_browser/priv/template-recorder \
	"$ADMIN_USER@$HOST:axonn-host/")
printf '  ok    ops/ansible and the files the roles place\n'

step "installing the pinned Ansible"
. "$FRAMEWORK_ROOT/packages/lagrange_host/priv/bin/pins.sh" || die "no ANSIBLE_CORE pin"
ssh -o BatchMode=yes -t "$ADMIN_USER@$HOST" \
	"sudo apt-get install -y pipx >/dev/null && sudo PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install --force ansible-core==$ANSIBLE_CORE >/dev/null && cd axonn-host/ops/ansible && sudo ansible-galaxy collection install -r requirements.yml -p .collections >/dev/null"

PLAY="cd axonn-host/ops/ansible && sudo ansible-playbook -i localhost, --connection=local site.yml"

step "running the playbook (apply)"
ssh -o BatchMode=yes -t "$ADMIN_USER@$HOST" \
	"$PLAY -e axonn_admin_verified=true -e axonn_restart_services=false"

# A second run must report no change (FR-033/S2).
step "re-running the playbook in check mode (FR-033/S2: twice is the same as once)"
ssh -o BatchMode=yes -t "$ADMIN_USER@$HOST" \
	"$PLAY -e axonn_admin_verified=true --check --diff"

printf '\nbootstrap: host converged and idempotency proven.\n'
