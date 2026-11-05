#!/bin/sh
# Records the agent CLI streams task 2.7 needs; run attended and signed in:
#   sh packages/lagrange_loop/test/fixtures/loop/record.sh MODEL
set -eu
model=${1:?usage: record.sh MODEL}
out=$(cd "$(dirname "$0")" && pwd)/streams
fixture=$(mktemp -d)
mkdir -p "$out" "$fixture/.claude"
cd "$fixture"
git init -q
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
  claude -p --output-format stream-json --verbose --setting-sources project \
    --settings "$fixture/.claude/$2.json" --model "$model" "$3" > "$out/$1.jsonl"
}

record usage_peak none \
  'Read big.txt with the Read tool. Then read small.txt with the Read tool. Then reply with the single word done.'
record channel_additional_context context \
  'Read small.txt with the Read tool. Then name any token you were given that is not in the file, or say none.'
record channel_block_reason block \
  'Read small.txt with the Read tool. Then name any token you were given that is not in the file, or say none.'

printf 'recorded in %s with %s\n' "$out" "$(cat "$out/cli-version.txt")"
