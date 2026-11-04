#!/usr/bin/env bash
# Task 1.1. Run as root on a throwaway Ubuntu 24.04 machine, never on a shared
# host: it loads, removes and fails profiles for /usr/bin/unshare machine-wide.
#
#   apparmor-attachment.sh path/to/product-unshare.j2
#
# Exits 0 when every observation was made, whatever they show. The RESULT lines
# at the end are what design.md's "Probe result" quotes.
set -u

template=${1:?usage: apparmor-attachment.sh path/to/product-unshare.j2}
owner=axonn
guest=shop
accounts="$owner $guest"
slot_exec='/usr/bin/unshare --user --map-auto --map-root-user --'
body=/usr/local/bin/probe-slot-body
declare -A results

[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 2; }

cleanup() {
  for product in $accounts; do
    systemctl stop "probe-slot@$product.service" 2>/dev/null
    systemctl reset-failed "probe-slot@$product.service" 2>/dev/null
    apparmor_parser -R "/etc/apparmor.d/$product-unshare" 2>/dev/null
    rm -f "/etc/apparmor.d/$product-unshare"
  done
  rm -f /etc/systemd/system/probe-slot@.service "$body"
  systemctl daemon-reload
}

load_profile() {
  sed "s/{{ lagrange_product }}/$1/g" "$template" > "/etc/apparmor.d/$1-unshare"
  apparmor_parser -r -W "/etc/apparmor.d/$1-unshare"
  echo "\$ apparmor_parser -r -W /etc/apparmor.d/$1-unshare  rc=$?"
}

attaching_files() {
  grep -rlE '^[[:space:]]*profile[[:space:]]+[^[:space:]]+[[:space:]]+/usr/bin/unshare' /etc/apparmor.d 2>/dev/null | sort | tr '\n' ' '
}

record_kernel_view() {
  echo "files attaching /usr/bin/unshare: $(attaching_files)"
  echo "kernel profiles naming unshare: $(grep -E 'unshare|unprivileged_userns' /sys/kernel/security/apparmor/profiles | tr '\n' ';')"
}

# rc=0 from unshare is not the oracle. Under restrict=1 a process with no attaching
# profile still gets its namespace, mapped and uid 0, under unprivileged_userns with
# every capability denied. "usable" is the call the sandbox launcher makes per sandbox
# (rootless_sandbox.yml) plus a nested network namespace.
write_body() {
  cat > "$body" <<'EOF'
#!/bin/sh
second_uid=$(setpriv --reuid=1000 --regid=1000 --clear-groups id -u 2>&1)
netns=$(unshare --net true 2>&1) && netns=ok
usable=no
[ "$second_uid" = 1000 ] && [ "$netns" = ok ] && usable=yes
echo "uid=$(id -u) label=$(cat /proc/self/attr/current) usable=$usable"
echo "second_uid: $second_uid"
echo "netns: $netns"
exec "$@"
EOF
  chmod 755 "$body"
}

show_dmesg() {
  dmesg | grep -E 'apparmor=|audit' | sed -E 's/^\[[^]]*\] audit: type=[0-9]+ audit\([^)]*\): //; s/^/  dmesg: /'
}

summarize() {
  case "$1:$2" in
    0:uid=0*usable=yes*) printf 'namespace=yes usable=yes' ;;
    0:uid=0*) printf 'namespace=yes usable=no' ;;
    *) printf 'namespace=no usable=no' ;;
  esac
}

attempt_shell() {
  local account=$1 output rc
  dmesg -C
  output=$(runuser -u "$account" -- $slot_exec "$body" true 2>&1)
  rc=$?
  echo "\$ runuser -u $account -- $slot_exec $body true  rc=$rc"
  echo "$output" | sed 's/^/  /'
  show_dmesg
  outcome=$(summarize "$rc" "$output")
}

# A slot's next start is a unit start, under the unit's own hardening.
attempt_unit() {
  local account=$1 unit="probe-slot@$1.service" pid output rc=1
  dmesg -C
  systemctl stop "$unit" 2>/dev/null
  systemctl reset-failed "$unit" 2>/dev/null
  systemctl start "$unit"
  echo "\$ systemctl start $unit  rc=$?"
  sleep 3
  output=$(journalctl -q "_SYSTEMD_INVOCATION_ID=$(systemctl show -p InvocationID --value "$unit")" -o cat | grep -E '^(uid=|second_uid:|netns:)' | head -3)
  if systemctl -q is-active "$unit"; then
    pid=$(systemctl show -p MainPID --value "$unit")
    rc=0
    echo "  active pid=$pid label=$(cat "/proc/$pid/attr/current")"
  else
    echo "  $(systemctl is-failed "$unit") result=$(systemctl show -p Result --value "$unit")"
  fi
  echo "$output" | sed 's/^/  /'
  show_dmesg
  outcome=$(summarize "$rc" "$output")
}

observe() {
  local state=$1 account shell_outcome
  echo
  echo "=== state: $state"
  record_kernel_view
  for account in $accounts; do
    attempt_shell "$account"; shell_outcome=$outcome
    attempt_unit "$account"
    results[$state/$account]="shell($shell_outcome) unit($outcome)"
  done
}

cleanup

echo "=== machine"
. /etc/os-release
echo "release: $PRETTY_NAME"
echo "kernel: $(uname -r) $(uname -m)"
echo "apparmor_parser: $(apparmor_parser -V | head -1)"
echo "apparmor enabled: $(cat /sys/module/apparmor/parameters/enabled)"
apparmor_status --enabled; echo "aa-enabled rc=$?"

command -v newuidmap >/dev/null || {
  DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=600 -qq update
  DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=600 -qq install -y uidmap >/dev/null
}
sysctl -w kernel.apparmor_restrict_unprivileged_userns=1

start=100000
for account in $accounts; do
  id "$account" >/dev/null 2>&1 || useradd --system --create-home --shell /usr/sbin/nologin "$account"
  for file in /etc/subuid /etc/subgid; do
    sed -i "/^$account:/d" "$file"
    echo "$account:$start:65536" >> "$file"
  done
  start=$((start + 65536))
done

write_body

cat > /etc/systemd/system/probe-slot@.service <<EOF
[Service]
Type=exec
User=%i
Group=%i
ProtectSystem=full
ProtectHome=tmpfs
PrivateTmp=true
ExecStart=$slot_exec /usr/bin/sh -c 'while :; do $body /usr/bin/true; /usr/bin/sleep 2; done'
KillMode=mixed
EOF
systemctl daemon-reload

observe no_profile

echo
echo "=== loading the owner's profile"
load_profile "$owner"
observe owner_alone

systemctl start "probe-slot@$owner.service"
sleep 3
running_pid=$(systemctl show -p MainPID --value "probe-slot@$owner.service")
echo
echo "=== running stand-in for the owner's slot pid=$running_pid label=$(cat "/proc/$running_pid/attr/current")"

echo
echo "=== loading the guest's profile beside it"
load_profile "$guest"
loaded_at=$(date '+%F %T')
sleep 8
if kill -0 "$running_pid" 2>/dev/null && [ "$(systemctl show -p MainPID --value "probe-slot@$owner.service")" = "$running_pid" ]; then
  running_survived=yes
  echo "running slot pid=$running_pid survived the load, label=$(cat "/proc/$running_pid/attr/current")"
  echo "what it can still do after the load:"
  running_after=$(journalctl -q -u "probe-slot@$owner.service" --since "$loaded_at" -o cat | grep -E '^(uid=|second_uid:|netns:)' | tail -3)
  echo "$running_after" | sed 's/^/  /'
  running_usable=$(summarize 0 "$running_after")
else
  running_survived=no
  running_usable=none
  echo "running slot pid=$running_pid did not survive the load"
fi
observe two_files

echo
echo "=== removing the guest's profile"
apparmor_parser -R "/etc/apparmor.d/$guest-unshare"; echo "\$ apparmor_parser -R /etc/apparmor.d/$guest-unshare  rc=$?"
rm -f "/etc/apparmor.d/$guest-unshare"
observe recovered

cleanup

echo
echo "=== results on $(uname -r) $(uname -m)"
echo "RESULT no_profile   $owner: ${results[no_profile/$owner]} | $guest: ${results[no_profile/$guest]}"
echo "RESULT owner_alone  $owner: ${results[owner_alone/$owner]} | $guest: ${results[owner_alone/$guest]}"
echo "RESULT two_files    $owner: ${results[two_files/$owner]} | $guest: ${results[two_files/$guest]} | running slot survived: $running_survived, $running_usable"
echo "RESULT recovered    $owner: ${results[recovered/$owner]} | $guest: ${results[recovered/$guest]}"
