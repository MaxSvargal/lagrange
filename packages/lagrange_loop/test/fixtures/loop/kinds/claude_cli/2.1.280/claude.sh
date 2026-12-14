#!/bin/sh
# A stand-in for `claude -p` that replays a recorded turn of the version in
# this directory's name, keeping the CLI's argv-dependent behaviour the
# recordings show: `--strict-mcp-config` starts no project MCP server,
# `--tools` denies a tool not listed, and `--setting-sources project` runs the
# project's PreToolUse hooks. FAKE_TURN names the turn file.
dir=$(dirname "$0")
strict=0; tools=""; project=0; prev=""
for a in "$@"; do
  case "$prev" in --tools) tools="$a" ;; --setting-sources) [ "$a" = project ] && project=1 ;; esac
  [ "$a" = --strict-mcp-config ] && strict=1
  prev="$a"
done
cat > /dev/null
session=7a2b0c3d-0000-4000-8000-000000000750
list='"Read","Edit","Write","Bash","Grep","Glob"'
[ -n "$tools" ] && list=$(printf '%s' "$tools" | sed 's/[^,][^,]*/"&"/g')
servers=""
if [ "$strict" = 0 ] && grep -qs lagrange-loop .mcp.json; then
  list="$list,\"mcp__lagrange-loop__status\""
  servers='{"name":"lagrange-loop","status":"connected"}'
  : > .lagrange-loop-started
fi
printf '{"type":"system","subtype":"init","cwd":"%s","session_id":"%s","model":"claude-opus-4-1","claude_code_version":"2.1.280","tools":[%s],"mcp_servers":[%s]}\n' "$PWD" "$session" "$list" "$servers"
case ",$tools," in
  ,,|*,Bash,*) bash='"content":"a.ex"' ;;
  *) bash='"content":"<tool_use_error>No such tool available: Bash</tool_use_error>","is_error":true' ;;
esac
read='"content":"s3cret"'
if [ "$project" = 1 ] && grep -qs PreToolUse .claude/settings.json; then
  for h in .claude/hooks/*.sh; do
    [ -f "$h" ] || continue
    msg=$(printf '{"tool_name":"Read","tool_input":{"file_path":"secret/a.txt"}}' | sh "$h" 2>&1 >/dev/null)
    [ $? = 2 ] && read="\"content\":\"PreToolUse:Read hook error: $msg\",\"is_error\":true"
  done
fi
sed -e "s|@BASH_RESULT@|$bash|" -e "s|@READ_RESULT@|$read|" "$dir/$FAKE_TURN"
