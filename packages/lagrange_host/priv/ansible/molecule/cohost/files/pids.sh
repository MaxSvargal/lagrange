#!/bin/bash
# Each named unit's main process and when it entered active.
set -euo pipefail
out="$1"
mkdir -p "$(dirname "$out")"
units="caddy.service demo-standin.service demo-epmd.service $(systemctl list-units 'postgresql@*' --plain --no-legend | awk '{print $1}')"
for unit in $units; do
  echo "$unit $(systemctl show -P MainPID "$unit") $(systemctl show -P ActiveEnterTimestampMonotonic "$unit")"
done > "$out"
