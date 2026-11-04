#!/bin/bash
# What a guest's converge must leave as it found. A guest's own files are out of scope here.
set -euo pipefail
out="$1"
mkdir -p "$(dirname "$out")"
{
  {
    find /etc /usr/local/bin /usr/local/sbin /opt/pipx -type f 2>/dev/null || true
    find /var/lib/garage -maxdepth 1 -name '.*' -type f 2>/dev/null || true
  } | grep -vE '^/etc/shop/|^/etc/systemd/system/(multi-user\.target\.wants/)?shop' \
    | sort | xargs -r -d '\n' sha256sum
  dpkg-query -W
  nft -s list ruleset
  cat /sys/kernel/security/apparmor/profiles 2>/dev/null | sort || true
} > "$out"
