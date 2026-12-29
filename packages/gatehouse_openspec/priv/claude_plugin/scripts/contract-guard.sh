#!/usr/bin/env bash
# PreToolUse on Write and Edit: an agent's write to a change's contract.yaml
# is refused (testing/FR-1035) unless the change is a draft
# (verification/FR-1342): its .openspec.yaml reads `status: draft`, and
# HEAD holds it as a draft or not at all. An approved contract changes only
# through a Spec Change Request a person decides; a draft's
# proposed/contract.yaml is open. The commit-time `readonly` step judges the
# same rule against the base. A contract of another repository is not guarded
# (verification/FR-1141).
set -u

input=$(cat)
file=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$input")

list=${CLAUDE_PROJECT_DIR:-$(jq -r '.cwd // ""' <<<"$input")}/.gatehouse.exs
if [ -f "$list" ]; then
  "$(dirname "$0")/path-in-repo.sh" "$list" "$file"
  [ $? -eq 1 ] && exit 0
fi

[[ "$file" =~ (^|/)changes/(archive/)?[^/]+/contract\.yaml$ ]] || exit 0
archived=${BASH_REMATCH[2]}

# The value of the top-level `status:` line on stdin, quotes and a comment dropped.
status_of() {
  sed -n -E "s/^status:[[:space:]]*[\"']?([A-Za-z-]+)[\"']?[[:space:]]*(#.*)?\$/\\1/p" | head -n 1
}

dir=$(dirname "$file")
if [ -n "$archived" ]; then
  why="it is archived"
else
  tree=$(status_of <"$dir/.openspec.yaml" 2>/dev/null)
  if [ "$tree" != draft ]; then
    why="the change is at status ${tree:-unknown}, not draft"
  elif held_text=$(git -C "$dir" show "HEAD:./.openspec.yaml" 2>/dev/null); then
    held=$(status_of <<<"$held_text")
    [ "$held" = draft ] && exit 0
    why="HEAD holds the change at status ${held:-unknown}"
  else
    exit 0
  fi
fi

cat >&2 <<MSG
$file is a change's contract, which an agent does not edit: $why. An agent
writes a contract only while its change is a draft. When the contract
cannot be met as written, write a Spec Change Request from
packages/gatehouse_openspec/priv/openspec/templates/scr.md into the change's
scr/ folder, and go on with the tasks it does not block.
MSG
exit 2
