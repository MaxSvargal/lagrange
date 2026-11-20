#!/bin/sh
# Records the agent CLI streams task 2.7 needs, with paths and account
# details scrubbed; run attended, signed in with the default config:
#   env -u CLAUDE_CONFIG_DIR sh packages/lagrange_loop/test/fixtures/loop/record.sh MODEL
# LOOP_STREAMS names another output directory.
set -eu
model=${1:?usage: record.sh MODEL}
out=${LOOP_STREAMS:-$(cd "$(dirname "$0")" && pwd)/streams}
not_signed_in='agent CLI not signed in: export CLAUDE_CODE_OAUTH_TOKEN (claude setup-token)'
command -v jq > /dev/null || { echo 'record.sh needs jq' >&2; exit 2; }
fixture=$(mktemp -d)
scrub='
  select(.type != "rate_limit_event")
  | if .type == "system" and .subtype == "init"
    then {type, subtype, cwd, session_id, tools, model, permissionMode, apiKeySource, claude_code_version, uuid}
    else . end
  | walk(if type == "string"
         then split("/private" + $fixture) | join("/fixture")
              | split($fixture) | join("/fixture")
              | split($home) | join("~")
         else . end)'
mkdir -p "$out" "$fixture/.claude"
cd "$fixture"
git init -q -b main
awk 'BEGIN { for (i = 1; i <= 3000; i++) print "line " i " of a long file" }' > big.txt
printf 'beta\n' > small.txt

cat > .claude/context.sh <<'HOOK'
printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"LOOP-MARKER-7Q"}}'
HOOK
cat > .claude/block.sh <<'HOOK'
printf '%s\n' '{"decision":"block","reason":"LOOP-MARKER-7Q"}'
HOOK
for channel in context block; do
  printf '{"hooks":{"PostToolUse":[{"matcher":"*","hooks":[{"type":"command","command":"sh %s/.claude/%s.sh"}]}]}}\n' \
    "$fixture" "$channel" > ".claude/$channel.json"
done
printf '{}\n' > .claude/none.json

claude --version > "$out/cli-version.txt"

record() {
  file="$out/$1.jsonl"
  claude -p --output-format stream-json --verbose --setting-sources project --strict-mcp-config \
    --settings "$fixture/.claude/$2.json" --model "$model" "$3" > "$file" || true

  if ! jq -e -s 'map(select(.type == "result")) | length == 1 and (.[0].is_error | not)' "$file" > /dev/null 2>&1; then
    if grep -q -e '"authentication_failed"' -e 'Not logged in' "$file"; then
      reason=$not_signed_in
    else
      reason="the agent CLI's stream for $1 holds no successful result"
    fi
    rm -f "$file"
    echo "$reason" >&2
    exit 1
  fi

  jq -c --arg fixture "$fixture" --arg home "$HOME" "$scrub" "$file" > "$file.tmp"
  mv "$file.tmp" "$file"
}

record usage_peak none \
  'Read big.txt with the Read tool. Then read small.txt with the Read tool. Then reply with the single word done.'
record channel_additional_context context \
  'Read small.txt with the Read tool. Then name any token you were given that is not in the file, or say none.'
record channel_block_reason block \
  'Read small.txt with the Read tool. Then name any token you were given that is not in the file, or say none.'

printf 'recorded in %s with %s\n' "$out" "$(cat "$out/cli-version.txt")"
