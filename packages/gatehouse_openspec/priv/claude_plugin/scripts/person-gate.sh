#!/usr/bin/env bash
# PreToolUse on Bash: a command whose words begin with a `person_gated:`
# sequence of .gatehouse.exs is refused unless the person answered
# `Yes, run it` to a question that names it, once per answer
# (verification/FR-1139). Each allowed run is a row of
# <git-common-dir>/gatehouse/command-runs.tsv.
set -u

input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0
field() { jq -j "$1 // \"\"" <<<"$input" 2>/dev/null; }

# shellcheck source=gate-lib.sh
. "$(dirname "$0")/gate-lib.sh"
root=$(gated_root "$(field .cwd)") || exit 0
settings=$root/_build/gatehouse_person_gate.json
[ -f "$settings" ] || exit 0

# The words of each gated command, one JSON array per line.
gated=$(command_words "$(field .tool_input.command)" | jq -cR --slurpfile settings "$settings" '
  split("\u001f") as $words
  | select(any($settings[0].person_gated[]; . as $gate | $words[:($gate | length)] == $gate))
  | $words')
[ -n "$gated" ] || exit 0

answer() {
  jq -cn --arg decision "$1" --arg reason "$2" '{hookSpecificOutput:
    {hookEventName: "PreToolUse", permissionDecision: $decision, permissionDecisionReason: $reason}}'
  exit 0
}

digest=$(field .tool_input.command | shasum -a 256 | cut -c1-12)
ask="Ask the person with AskUserQuestion, the approving option labelled \`Yes, run it\`:
$(jq -r --arg digest "$digest" '"Run `\(.tool_input.command)`? cmd:\($digest)"' <<<"$input")"

# The ids of the questions that grant the command, newest first: asked and
# answered after the last user line that holds text.
grants() {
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
verb=$(head -n 1 <<<"$gated" | jq -r '.[:2] | join(" ") | gsub("[\t\n]"; " ")')

# Appends the run's row under authority $2, for the call $1.
record() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(field .session_id)" \
    "$1" "$digest" "$2" "$verb" 2>/dev/null >>"$ledger" ||
    answer deny "The run cannot be recorded in $ledger, so it is not allowed."
}

granted=$(grants)
[ -n "$granted" ] || answer deny "This command runs only on the person's answer. $ask"

# One call at a time reads the ledger and spends an answer.
mkdir -p "$common/gatehouse" 2>/dev/null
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
  record "$id" "answer:$id"
  answer allow "The person answered \`Yes, run it\` to $id."
done
answer deny "The answer ${granted%%$'\n'*} is spent: it allowed one run of this command. $ask"
