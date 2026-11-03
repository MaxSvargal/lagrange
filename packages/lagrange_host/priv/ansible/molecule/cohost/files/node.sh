#!/bin/bash
# node.sh ACCOUNT EPMD_PORT COOKIE TARGET_NODE prints what a ping from a hidden node returns.
# An empty EPMD_PORT leaves ERL_EPMD_PORT unset.
set -uo pipefail
account="$1"; port="$2"; cookie="$3"; target="$4"
exec timeout 30 runuser -u "$account" -- env ${port:+ERL_EPMD_PORT="$port"} HOME=/tmp \
  erl -noshell -hidden -name "probe$$@127.0.0.1" -setcookie "$cookie" \
  -eval "io:format(\"~p~n\", [net_adm:ping('$target')]), halt()."
