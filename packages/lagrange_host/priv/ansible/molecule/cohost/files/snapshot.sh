#!/bin/bash
# What a guest's converge must leave as it found. A guest's own files are out of scope here.
set -euo pipefail
out="$1"
mkdir -p "$(dirname "$out")"
guest="^/etc/shop/|^/etc/systemd/(system|user)/([^/]+\.wants/)?shop[^/]*(/|$)|^/usr/local/s?bin/shop-"
guest="$guest|^/var/lib/garage/\.(provisioned|bucket-rules)-shop$|^/etc/systemd/system/user@$(id -u shop)\.service\.d/"
{
  {
    find /etc /usr/local/bin /usr/local/sbin /opt/pipx -type f 2>/dev/null || true
    find /var/lib/garage -maxdepth 1 -name '.*' -type f 2>/dev/null || true
  } | grep -vE "$guest" | sort | xargs -r -d '\n' sha256sum
  { find /etc /usr/local/bin /usr/local/sbin /opt/pipx -type l -printf '%p -> %l\n' 2>/dev/null || true; } \
    | grep -vE "$guest" | sort
  dpkg-query -W
  nft -s list ruleset
  cat /sys/kernel/security/apparmor/profiles 2>/dev/null | sort || true
} > "$out"
