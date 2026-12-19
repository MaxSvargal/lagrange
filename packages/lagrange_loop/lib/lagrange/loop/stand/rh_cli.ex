defmodule Lagrange.Loop.Stand.RhCli do
  @moduledoc """
  `rh-claude`, the rehearsal's scripted agent CLI (`testing/FR-12192`),
  run by the real `Lagrange.Loop.Agent.Cli` as its `:executable`. A turn
  reads the prompt's `Change:` and `Tasks:` fields and counts its turn per
  change, task list and role, so slots run it in parallel. Each turn first
  dumps its `pwd` and environment to `probes/RUN-KEY-TURN.env` under the
  install directory, and its stderr goes to `stderr.log` there. A
  reviewer turn reads each `lib/` module and answers `pass`; a coder turn
  plays, for each task, the action of `rehearsal/CHANGE/script` in the worktree
  for its turn (default `edit`): `edit` copies `rehearsal/CHANGE/TASK/`,
  `fail` copies it and breaks each `lib/` module, `commit` copies it and
  commits, `hang S` writes nothing for S seconds, `ask TEXT` ends blocked
  on TEXT, `exit N TEXT` prints TEXT and exits N.
  """
  @moduledoc tier: :internal

  @script ~S"""
  exec 2>>"$rh/stderr.log"
  case "$1" in
    --version) echo '2.1.0 (Claude Code)'; exit 0 ;;
    auth) echo '{"loggedIn": true}'; exit 0 ;;
  esac
  session=rh-session
  schema=
  while [ $# -gt 0 ]; do
    case "$1" in
      --session-id|--resume) session=$2; shift ;;
      --json-schema) schema=$2; shift ;;
    esac
    shift
  done
  prompt=$(cat)
  change=$(printf '%s\n' "$prompt" | sed -n 's/^Change: //p' | head -n 1)
  tasks=$(printf '%s\n' "$prompt" | sed -n 's/^Tasks: //p' | head -n 1 | tr -d ',')
  [ -n "$change" ] || change=$(basename "$PWD")
  role=coder
  case "$schema" in *'"verdict"'*) role=reviewer ;; esac
  key=$(printf "%s-%s-%s" "$change" "$tasks" "$role" | tr -c "A-Za-z0-9._-" _)
  run=$(printf "%s" "${LAGRANGE_LOOP_RUN:-run}" | tr -c "A-Za-z0-9._-" _)
  mkdir -p "$rh/state" "$rh/probes"
  n=$(( $(cat "$rh/state/$key" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$rh/state/$key"
  { echo "pwd=$PWD"; env | sort; } > "$rh/probes/$run-$key-$n.env"
  edit='{"type":"tool_use","id":"t1","name":"Edit"}'
  event() {
    printf '{"type":"assistant","session_id":"%s","message":{"id":"%s-%s","usage":{"input_tokens":1000,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":10},"content":[%s]}}\n' "$session" "$key" "$n" "${3:-$edit}"
    printf '{"type":"result","session_id":"%s","result":"%s","structured_output":%s,"total_cost_usd":0}\n' "$session" "$1" "$2"
  }
  if [ "$role" = reviewer ]; then
    reads=$(find lib -name '*.ex' 2>/dev/null | awk '{ printf "%s{\"type\":\"tool_use\",\"id\":\"r%d\",\"name\":\"Read\"}", (NR > 1 ? "," : ""), NR }')
    event pass '{"verdict":"pass","findings":[],"summary":"judged"}' "$reads"
    exit 0
  fi
  script="rehearsal/$change/script"
  commit= hang= ask= code= text=
  for t in $tasks; do
    set -- $(awk -v t="$t" -v n="$n" '$1 == t && $2 == n { $1 = ""; $2 = ""; print; exit }' "$script" 2>/dev/null)
    action=${1:-edit}
    [ $# -gt 0 ] && shift
    case $action in
      edit|fail|commit) [ -d "rehearsal/$change/$t" ] && cp -R "rehearsal/$change/$t/." . ;;
    esac
    case $action in
      fail) (cd "rehearsal/$change/$t" && find lib -name '*.ex') | while read -r f; do echo 'RED.missing()' >> "$f"; done ;;
      commit) commit=1 ;;
      hang) hang=${1:-3600} ;;
      ask) ask="$*" ;;
      exit) code=$1; shift; text="$*" ;;
    esac
  done
  if [ -n "$code" ]; then echo "$text"; exit "$code"; fi
  if [ -n "$hang" ]; then exec sleep "$hang"; fi
  if [ -n "$commit" ]; then
    git -C "$PWD" add -A
    git -C "$PWD" commit -q -m "rh: $change $tasks"
  fi
  if [ -n "$ask" ]; then
    event "$ask" "{\"done\":\"nothing\",\"fragile\":\"nothing\",\"next\":\"nothing\",\"partial\":true,\"blocked\":{\"kind\":\"product_question\",\"evidence\":\"rehearsal script\",\"text\":\"$ask\"}}"
  else
    event "did $change $tasks" "{\"done\":\"did $change $tasks\",\"fragile\":\"nothing\",\"next\":\"the next task\"}"
  fi
  """

  @doc "Installs `rh-claude` under `dir` and returns its path."
  def install!(dir) do
    File.mkdir_p!(dir)
    path = Path.join(dir, "rh-claude")
    File.write!(path, "#!/bin/sh\nrh='#{String.replace(dir, "'", "'\\''")}'\n" <> @script)
    File.chmod!(path, 0o755)
    path
  end

  @doc "The env probes of the CLI installed under `dir`: `%{file name => body}`."
  def probes(dir) do
    for file <- Path.wildcard(Path.join([dir, "probes", "*.env"])),
        into: %{},
        do: {Path.basename(file), File.read!(file)}
  end
end
