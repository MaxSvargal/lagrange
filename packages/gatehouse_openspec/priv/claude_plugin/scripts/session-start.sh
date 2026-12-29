#!/usr/bin/env bash
# SessionStart: prepares the checkout holding the input's cwd once per
# mix.lock (testing/FR-1003). deps.get, compile and gatehouse.githooks run in
# the gates' env in a background session of their own logging to _build/; the stamp
# _build/gatehouse_prepared holds the lock's hash, the env and the steps that
# passed (testing/FR-1069), then the deps and build paths set. A matching
# stamp skips the steps it names; gatehouse.githooks always runs, and once a
# step runs every later one does. Where mix is lagrange-mix
# gatehouse.githooks is a git config here, never a seat run (coding-loop/FR-2128). A deps/ copied from the shared cache of this
# lock (its .gatehouse_deps_cache holds the first 16 hex digits of the lock's
# sha256) needs no deps.get (testing/FR-1109); a deps/ or _build/ that links elsewhere is
# first replaced by a clone of its own, copy-on-write where the disk allows,
# with no stamp, so this lock's fetch and build never reach a checkout on
# another; a dangling link is removed, and each is named (testing/FR-1307). A
# linked worktree lacking deps/, _build/ or a node_modules/ beside a tracked
# package.json clones the main checkout's first (testing/FR-1507). A link of
# the session's build root under _build (MIX_BUILD_ROOT) that resolves to
# nothing is pointed at what the checkout's own link names (testing/FR-9333),
# as a copy of _build/ENV leaves a relative priv link. The hook waits
# GATEHOUSE_PREPARE_WAIT seconds (240, inside hooks.json's 300) and never
# blocks the session: a failed or still-running step goes to the agent as
# context. A session whose project directory is another repository than the
# checkout is told that the checkout's own hooks are not active
# (testing/FR-1035). The session's id is exported to the session as
# LAGRANGE_SESSION_ID through CLAUDE_ENV_FILE, the name an orchestrator
# client's acts and its hand-off client file carry (coding-loop/FR-197,
# coding-loop/FR-198). A kit checkout the checkout's own `lagrange-path`
# file names is the steps' LAGRANGE_PATH and is exported to the session the
# same way (verification/FR-1300). A session started as the orchestrator
# (the plugin's lagrange-orchestrator agent, or LAGRANGE_ROLE=orchestrator)
# also starts `brief --orchestrator --opening --json --read-only` in the
# background into _build/lagrange_opening.json, never waited on, under the
# session's own MIX_ENV (dev when unset), never the gates' test store
# (coding-loop/FR-704).
set -u

input=$(cat)
session=$(jq -r '.session_id // "" | tostring' <<<"$input" 2>/dev/null || true)
case "$session" in
"" | *[!A-Za-z0-9_-]*) ;;
*) [ -z "${CLAUDE_ENV_FILE:-}" ] || echo "export LAGRANGE_SESSION_ID=$session" >>"$CLAUDE_ENV_FILE" ;;
esac

# testing/FR-1351: every shell of the session starts its VMs with scheduler
# busy-wait off. The line is evaluated when the env file is sourced, so it
# keeps the shell's own ERL_AFLAGS and any +sbwt already in it, adds no +S
# and adds nothing a second time.
[ -z "${CLAUDE_ENV_FILE:-}" ] || cat >>"$CLAUDE_ENV_FILE" <<'LINE'
case " ${ERL_AFLAGS:-} " in *" +sbwt "*) ;; *) export ERL_AFLAGS="${ERL_AFLAGS:+$ERL_AFLAGS }+sbwt none +sbwtdcpu none +sbwtdio none" ;; esac
LINE

dir=$(jq -r '.cwd // ""' <<<"$input")
[ -n "$dir" ] || dir=$PWD
while [ "$dir" != / ] && [ ! -f "$dir/.gatehouse.exs" ]; do dir=$(dirname "$dir"); done
[ -f "$dir/.gatehouse.exs" ] || exit 0
cd "$dir" || exit 0

loop_env=${MIX_ENV:-dev}
export MIX_ENV=${MIX_ENV:-test}
stamp=_build/gatehouse_prepared
log=_build/gatehouse_prepare.log
step_file=_build/gatehouse_prepare.step
lock=$({ cat mix.lock 2>/dev/null || true; } | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1)
key="$lock $MIX_ENV"
cached=""
if [ ! -L deps ] && [ "$(cat deps/.gatehouse_deps_cache 2>/dev/null)" = "${lock:0:16}" ]; then
  cached=1
fi
all=deps.get,compile,gatehouse.githooks
vars=""
# Then each of MIX_DEPS_PATH and MIX_BUILD_PATH the steps run with, made
# absolute, one `NAME=path` line each; no line records that none was set
# (verification/FR-1051). scoped-tests.sh runs an edited test with them.
for var in MIX_DEPS_PATH MIX_BUILD_PATH; do
  value=${!var:-}
  [ -n "$value" ] || continue
  case "$value" in /*) ;; *) value="$PWD/$value" ;; esac
  vars="$vars
$var=$value"
done
want="$key $all$vars"

notes=""
context() {
  notes="${notes:+$notes

}$1"
}

emit() {
  [ -z "$notes" ] ||
    jq -n --arg text "$notes" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $text}}'
}
trap emit EXIT

# An orchestrator client's compaction trigger (coding-loop/FR-198) goes out
# with this hook's context, hooks.json holding one SessionStart entry.
handoff=$(printf '%s' "$input" | "$(dirname "$0")/orchestrator-handoff.sh" 2>/dev/null |
  jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null || true)
[ -z "$handoff" ] || context "$handoff"

common_dir() { git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null; }

project=${CLAUDE_PROJECT_DIR:-}
if [ -n "$project" ] && [ "$(common_dir "$project")" != "$(common_dir "$dir")" ]; then
  context "This session's project directory is $project, but it works in $dir, a checkout of another repository. $dir's own hooks are not active in this session: its .claude/settings.json and the plugins it enables were not loaded, and $project's hooks run instead. Start a session in $dir to work there under its hooks."
fi

failed() {
  context "gatehouse could not prepare $dir: \`mix $1\` failed. Run it there before \`mix precommit\`, which fails until it passes. Its output ends:
$(tail -n 20 <<<"$2")"
}

# verification/FR-1300: the checkout's own kit file beats the inherited
# LAGRANGE_PATH for the steps and for the session; a file naming no
# directory is named and ignored.
# shellcheck source=gate-lib.sh
. "$(dirname "$0")/gate-lib.sh"
if kit=$(kit_path "$dir"); then
  export LAGRANGE_PATH=$kit
  [ -z "${CLAUDE_ENV_FILE:-}" ] || printf 'export LAGRANGE_PATH=%q\n' "$kit" >>"$CLAUDE_ENV_FILE"
elif [ $? -eq 2 ]; then
  context "$(kit_file "$dir") names $(head -n 1 "$(kit_file "$dir")"), which is not a directory, so this session keeps LAGRANGE_PATH=${LAGRANGE_PATH:-(unset)}. Write the kit checkout's absolute path there, or remove the file."
fi

# testing/FR-1307: _build first, so the stamp removed is this checkout's
# own and never the link target's.
for link in _build deps; do
  [ -L "$link" ] || continue
  target=$(readlink "$link")
  shared=$(cd -P "$link" 2>/dev/null && pwd) || shared=""
  rm -f "$link"
  if [ -n "$shared" ] && clone_tree "$shared" "$link"; then
    context "$dir/$link linked to $shared; this session builds in a copy of its own there, and $shared is left as it was."
  elif [ -n "$shared" ]; then
    context "$dir/$link linked to $shared, which could not be copied; the link is removed and $link starts empty."
  else
    context "$dir/$link linked to $target, which does not exist; the link is removed and $link starts empty."
  fi
  rm -f "$stamp"
done

# testing/FR-1507: a linked worktree lacking deps, _build or the
# node_modules beside a tracked package.json starts from the main
# checkout's, the parent of a non-bare common dir.
common=$(common_dir "$dir")
if [ -n "$common" ] && [ "$(basename "$common")" = .git ] &&
  [ "$(git rev-parse --path-format=absolute --git-dir 2>/dev/null)" != "$common" ]; then
  main=$(dirname "$common")
  modules=$(git ls-files -- '*package.json' 2>/dev/null | while read -r file; do
    case "$file" in (package.json) echo node_modules ;; (*/package.json) echo "${file%/package.json}/node_modules" ;; esac
  done)
  for seed in _build deps $modules; do
    [ -e "$seed" ] || [ -L "$seed" ] || [ ! -d "$main/$seed" ] && continue
    mkdir -p "$(dirname "$seed")"
    clone_tree "$main/$seed" "$seed" || continue
    if [ "$seed" = _build ]; then
      rm -f "$stamp"
      find _build -path '*/.mix/compile.erlang' -type f -delete 2>/dev/null
    fi
    context "$dir/$seed was missing; this session starts from a clone of $main/$seed, which is left as it was."
  done
fi

# testing/FR-9333
here=$(pwd -P)
root=$(cd -P "${MIX_BUILD_ROOT:-/nonexistent}" 2>/dev/null && pwd) || root=""
case "$root" in
"$here"/_build/?*)
  find "$root" -type l 2>/dev/null | while read -r link; do
    [ -e "$link" ] && continue
    own="_build/${link#"$root/"}"
    target=$(readlink "$own") || continue
    case "$target" in /*) ;; *) ln -sfn "$here/${own%/*}/$target" "$link" 2>/dev/null ;; esac
  done
  ;;
esac

agent=$(jq -r '.agent_type // .agent // ""' <<<"$input" 2>/dev/null || true)
case "$agent" in *lagrange-orchestrator) role=orchestrator ;; *) role=${LAGRANGE_ROLE:-} ;; esac
if [ "$role" = orchestrator ]; then
  mkdir -p _build
  (
    trap - EXIT
    trap '' HUP
    MIX_ENV=$loop_env mix lagrange.loop brief --orchestrator --opening --json --read-only >_build/lagrange_opening.json.tmp 2>/dev/null &&
      mv _build/lagrange_opening.json.tmp _build/lagrange_opening.json
  ) </dev/null >/dev/null 2>&1 &
fi

passed=""
if [ -f "$stamp" ]; then
  first=$(head -n 1 "$stamp")
  case "$first" in
  "$key "*) [ "$(tail -n +2 "$stamp")" != "${vars#?}" ] || passed=${first#"$key "} ;;
  esac
fi
run=()
for step in deps.get compile gatehouse.githooks; do
  [ "$step" = deps.get ] && [ -n "$cached" ] && continue
  if [ ${#run[@]} -eq 0 ] && [ "$step" != gatehouse.githooks ] && [ -d deps ]; then
    case ",$passed," in *",$step,"*) continue ;; esac
  fi
  run+=("$step")
done

# verification/FR-1139: the person gate reads the settings as an exported file.
export_gate() {
  grep -q person_gated .gatehouse.exs 2>/dev/null || return 0
  output=$(mix gatehouse.openspec.gate_export 2>&1) || failed gatehouse.openspec.gate_export "$output"
}

# coding-loop/FR-2128
seat_hooks() {
  [ "$(basename "$(readlink -f "$(command -v mix)")")" = lagrange-mix ] || return 1
  local path
  path=$(git config core.hooksPath) && [ -d "$path" ] && return 0
  for path in packages/gatehouse/priv/githooks deps/gatehouse/priv/githooks; do
    [ -d "$path" ] && git config core.hooksPath "$path" && return 0
  done
  return 1
}

if [ "${run[*]}" = gatehouse.githooks ]; then
  seat_hooks ||
    output=$(mix gatehouse.githooks 2>&1) || failed gatehouse.githooks "$output"
  export_gate
  exit 0
fi
# A seat would set its own hooks path, not this checkout's.
seat_hooks && run=("${run[@]:0:${#run[@]}-1}")

mkdir -p _build
: >"$log"
# The steps run in a session and process group of their own, so a hang-up or
# a termination sent to the hook's group leaves them running (testing/FR-1067).
if command -v setsid >/dev/null; then
  detach=(setsid)
elif command -v perl >/dev/null; then
  detach=(perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV')
else
  detach=()
  context "gatehouse could not detach the preparation of $dir from this session: neither setsid nor perl is on the PATH, so ending the session's process group stops it."
fi
steps='trap "" HUP
log=$1 step_file=$2 want=$3 stamp=$4
shift 4
for step in "$@"; do
  echo "$step" >"$step_file"
  echo "== mix $step" >>"$log"
  mix "$step" >>"$log" 2>&1 || exit 1
done
printf "%s\n" "$want" >"$stamp"'
# Not the agent's own shell call, so they wait out a busy check host (deployment/FR-12264).
LAGRANGE_MIX_MAX_WAIT_S=${LAGRANGE_MIX_MAX_WAIT_S:-7200} \
  ${detach[@]+"${detach[@]}"} bash -c "$steps" steps "$log" "$step_file" "$want" "$stamp" "${run[@]}" </dev/null >/dev/null 2>&1 &
pid=$!

deadline=$((SECONDS + ${GATEHOUSE_PREPARE_WAIT:-240}))
while kill -0 "$pid" 2>/dev/null && [ "$SECONDS" -lt "$deadline" ]; do sleep 0.2; done

if kill -0 "$pid" 2>/dev/null; then
  context "gatehouse is still preparing $dir: \`mix $(cat "$step_file")\` runs in the background, writing to $dir/$log. \`mix precommit\` waits on Mix's build lock until it ends; $dir/$stamp appears once every step has passed."
elif ! wait "$pid"; then
  failed "$(cat "$step_file")" "$(cat "$log")"
else
  export_gate
fi
exit 0
