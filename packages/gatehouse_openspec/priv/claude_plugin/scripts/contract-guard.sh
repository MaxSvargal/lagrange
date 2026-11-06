#!/usr/bin/env bash
# PreToolUse on Write and Edit: an agent's write to a change's contract.yaml
# is refused (testing/FR-1035). A contract changes only through a Spec
# Change Request a person decides; a draft's proposed/contract.yaml is open.
set -u

input=$(cat)
file=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$input")

if [[ "$file" =~ (^|/)changes/(archive/)?[^/]+/contract\.yaml$ ]]; then
  cat >&2 <<MSG
$file is a change's contract, which an agent does not edit. When the contract
cannot be met as written, write a Spec Change Request from
packages/gatehouse_openspec/priv/openspec/templates/scr.md into the change's
scr/ folder, and go on with the tasks it does not block.
MSG
  exit 2
fi
exit 0
