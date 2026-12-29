#!/usr/bin/env bash
# PreToolUse on Bash: a command whose words begin with a `person_gated:`
# sequence of .gatehouse.exs is refused unless the main session holds a grant
# for it: the person's `Yes, run it` to a question that names it, once per
# answer (verification/FR-1139), or a `standing_permissions:` entry
# (verification/FR-1140). Each allowed run is a row of
# <git-common-dir>/gatehouse/command-runs.tsv.
set -u

input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0
field() { jq -j "$1 // \"\"" <<<"$input" 2>/dev/null; }

# shellcheck source=gate-lib.sh
. "$(dirname "$0")/gate-lib.sh"
root=$(gated_root "$(field .cwd)") || exit 0
settings=$root/_build/gatehouse_person_gate.json
# The exported settings follow .gatehouse.exs: one export per text of it.
hash=$(shasum -a 256 <"$root/.gatehouse.exs" | cut -d' ' -f1)
current() { [ "$(jq -r .hash "$settings" 2>/dev/null)" = "$hash" ]; }
tried=$root/_build/gatehouse_person_gate.tried
if ! current && [ "$(cat "$tried" 2>/dev/null)" != "$hash" ]; then
  mkdir -p "$root/_build" && printf '%s' "$hash" >"$tried"
  prepared_mix "$root" gatehouse.openspec.gate_export >/dev/null 2>&1
fi
[ -f "$settings" ] || exit 0
# A copy of an older text still says what is gated, and permits nothing.
permit=false
current && permit=true

# gated: the words of each gated command. permissions: the entries that cover
# them, none when one is not covered. whole: a permission covers every command
# of the line and no substitution hides another.
plan=$(command_words "$(field .tool_input.command)" | jq -ncR --slurpfile settings "$settings" --argjson permit "$permit" '
  def listed($sequences): . as $words
    | first($sequences[] | select((.command? // .) as $gate | $words[:($gate | length)] == $gate)) // null;
  def verb: .[:2] | join(" ") | gsub("[\t\n]"; " ");
  $settings[0] as {person_gated: $gates, standing_permissions: $recorded}
  | (if $permit then $recorded else [] end) as $permissions
  | [inputs | split("\u001f") | map(gsub("\u001e"; "\n"))] as $commands
  | [$commands[] | select(listed($gates))] as $gated
  | [$gated[] | {id: listed($permissions).id, verb: verb}] as $covered
  | {gated: $gated, verb: ($gated[0] // [] | verb),
     permissions: (if all($covered[]; .id) then $covered | unique else [] end),
     whole: (all($commands[]; listed($permissions)) and all($commands[][]; contains("\u0002") | not))}')
of_plan() { jq -r "$@" <<<"$plan"; }
[ "$(of_plan '.gated | length')" -gt 0 ] || exit 0

answer() {
  jq -cn --arg decision "$1" --arg reason "$2" '{hookSpecificOutput:
    {hookEventName: "PreToolUse", permissionDecision: $decision, permissionDecisionReason: $reason}}'
  exit 0
}

[ -z "$(field .agent_id)" ] ||
  answer deny "This command is the person's to grant and only the main session runs it, not the subagent $(field .agent_id): hand it back to the main session."
case ${GATEHOUSE_ACTOR:-} in
agent | runner)
  answer deny "This command is the person's to grant and only the main session runs it, not a loop session (GATEHOUSE_ACTOR=$GATEHOUSE_ACTOR): hand it back as a person's step."
  ;;
esac

digest=$(field .tool_input.command | shasum -a 256 | cut -c1-12)
ask="Ask the person with AskUserQuestion, the approving option labelled \`Yes, run it\`:
$(jq -r --arg digest "$digest" '"Run `\(.tool_input.command)`? cmd:\($digest)"' <<<"$input")"

# The ids of the questions that grant the command, newest first: asked and
# answered after the last user line that holds text.
answers() {
  local transcript
  transcript=$(field .transcript_path)
  [ -f "$transcript" ] || return 0
  jq -nrR --argjson input "$input" --arg token "cmd:$digest" '
    def blocks($kind): .message.content | arrays | .[] | select(.type == $kind);
    $input.tool_input.command as $command
    | reduce (inputs | fromjson? | objects) as $line ({asked: {}, granted: []};
        if $line.type == "assistant" then
          reduce ($line | blocks("tool_use") | select(.name == "AskUserQuestion")) as $ask (.;
            .asked[$ask.id] = [$ask.input.questions[]?.question])
        elif $line.type != "user" then .
        elif ($line.message.content | type) == "string" or any($line | blocks("text"); true) then
          {asked: {}, granted: []}
        else
          reduce ($line | blocks("tool_result")) as $result (.;
            if any(.asked[$result.tool_use_id][]?; . as $question
                | contains($command) and [scan("cmd:[0-9A-Za-z]*")] == [$token]
                and ($line.toolUseResult | objects | .answers[$question]) == "Yes, run it")
            then .granted = [$result.tool_use_id] + .granted else . end)
        end)
    | .granted[]' "$transcript"
}

common=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) ||
  answer deny "$root is in no git repository, so the run cannot be recorded."
ledger=$common/gatehouse/command-runs.tsv

# Appends the row of the call $1 under authority $2 with verb $3.
record() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(field .session_id)" \
    "$1" "$digest" "$2" "$3" 2>/dev/null >>"$ledger" ||
    answer deny "The run cannot be recorded in $ledger, so it is not allowed."
}

# A gated `git commit` says who approved it.
# shellcheck disable=SC2016
trailer() {
  [ "$(of_plan --arg trailer "Approved-By: $1" 'all(.gated[] | select(.[:2] == ["git", "commit"]);
    any(.[]; split("\n") | any(.[]; . == $trailer or . == "--trailer=" + $trailer)))')" = true ] ||
    answer deny "This commit runs under a grant, so its message needs the trailer \`Approved-By: $1\` on a line of its own. $ask"
}

mkdir -p "$common/gatehouse" 2>/dev/null
granted=$(answers)
if [ -n "$granted" ]; then
  # One call at a time reads the ledger and spends an answer.
  lock=$ledger.lock
  for _ in $(seq 50); do
    mkdir "$lock" 2>/dev/null && locked=1 && break
    sleep 0.1
  done
  [ -n "${locked:-}" ] || answer deny "$lock is held by another call; remove it when no call runs, then run the command again."
  trap 'rmdir "$lock"' EXIT

  for id in $granted; do
    awk -F '\t' -v id="$id" -v digest="$digest" '$3 == id && $4 == digest { found = 1 } END { exit !found }' \
      "$ledger" 2>/dev/null && continue
    trailer person
    record "$id" "answer:$id" "$(of_plan .verb)"
    answer allow "The person answered \`Yes, run it\` to $id."
  done
fi

if [ "$(of_plan '.permissions | length')" -gt 0 ]; then
  trailer orchestrator
  while IFS=$'\t' read -r id verb; do
    record "$(field .tool_use_id)" "permission:$id" "$verb"
  done < <(of_plan '.permissions[] | [.id, .verb] | @tsv')
  # The rest of the line is not the permission's: the session's own rules judge it.
  [ "$(of_plan .whole)" = true ] || exit 0
  answer allow "Standing permission $(of_plan '[.permissions[].id] | join(", ")')."
fi

[ -z "$granted" ] || answer deny "The answer ${granted%%$'\n'*} is spent: it allowed one run of this command. $ask"
answer deny "This command runs only on the person's answer. $ask"
