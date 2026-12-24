#!/usr/bin/env bash
# SessionStart (relayed by session-start.sh) and PostToolUse. A session
# that loads the lagrange-orchestrator skill (PostToolUse of the Skill
# tool) or starts as the plugin's lagrange-orchestrator agent is
# registered here as an orchestrator client (coding-loop/FR-10305): its client
# file gatehouse/orchestrator-client-<id> under the git common directory,
# the one `mix lagrange.loop brief --orchestrator` also writes. Each
# compaction of a client adds the re-orientation as additional context
# (coding-loop/FR-10306). It also raises a hand-off trigger, once per trigger
# per session (coding-loop/FR-198):
# the compaction trigger on a SessionStart of source `compact`, the context
# trigger when the transcript's last assistant line reports at least
# `context_tokens` of input, cache-read and cache-creation tokens, and the
# window trigger (coding-loop/FR-753) once per window, when the context has
# grown by `window_tokens` since the size `window open` wrote to
# orchestrator-client-<id>.window, or at a compaction. The
# settings are the copy the brief exports beside the client files
# (gatehouse/orchestrator-handoff.json), so no Elixir starts here; without
# it every trigger is off. Any
# other session, a missing file or an unreadable transcript is silent; the
# hook never stops a tool call and always exits 0.
set -u
trap 'exit 0' ERR
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat) || exit 0
field() { jq -r --arg k "$1" '.[$k] // "" | tostring' <<<"$input" 2>/dev/null || true; }

session=$(field session_id)
event=$(field hook_event_name)
dir=$(field cwd)
case "$session" in "" | */* | .*) exit 0 ;; esac
[ -n "$dir" ] && [ -d "$dir" ] || exit 0

common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
client="$common/gatehouse/orchestrator-client-$session"

case "$event:$(field tool_name):$(jq -r '.tool_input.skill // .agent_type // .agent // "" | tostring' <<<"$input" 2>/dev/null)" in
PostToolUse:Skill:lagrange-orchestrator | PostToolUse:Skill:*:lagrange-orchestrator | SessionStart::*lagrange-orchestrator)
  if [ ! -f "$client" ]; then
    mkdir -p "${client%/*}" 2>/dev/null && date -u +%Y-%m-%dT%H:%M:%SZ >"$client" 2>/dev/null
  fi
  ;;
esac
[ -f "$client" ] || exit 0

settings="$common/gatehouse/orchestrator-handoff.json"
setting() { jq -r --arg k "$1" '.[$k] // "" | tostring' "$settings" 2>/dev/null || true; }

# Once per trigger: a marker beside the client file.
once() {
  local marker="$client.$1"
  [ -e "$marker" ] && return 1
  : >"$marker" 2>/dev/null || return 1
}

say() {
  jq -n --arg event "$event" --arg text "$1" \
    '{hookSpecificOutput: {hookEventName: $event, additionalContext: $text}}'
}

resume="then hand off: in the desktop app through the session hand-off tool with the resume prompt, elsewhere by ending the turn with the resume: line as its last line, never with a question. The fresh session starts with mix lagrange.loop brief --orchestrator."

# The window the session opened (gatehouse/orchestrator-client-<id>.window:
# its number and opening size) and its once-marker.
window=""
opened=""
if [ -f "$client.window" ]; then
  read -r window opened <"$client.window" 2>/dev/null || true
fi
case "$window$opened" in "" | *[!0-9]*) window="" ;; esac
close="run mix lagrange.loop window close --note \"<what held the window back>\", write a lesson or a draft for each miss, then plan the next window with plan entries and keep the session."

texts=()
case "$event" in
SessionStart)
  [ "$(field source)" = compact ] || exit 0
  texts+=("This orchestrator session was compacted, and the compaction cut the skill's text and its rules. Before anything else: 1. load the gatehouse-openspec:lagrange-orchestrator skill again with the Skill tool; 2. run mix lagrange.loop brief --orchestrator before any other loop call, through the loop host's MCP server (lagrange-loop) or over ssh where the loop runs on a host; 3. start the inbox wait, mix lagrange.loop inbox --for orchestrator --wait 600, in the background; 4. read the memory index (MEMORY.md) and follow its hard rules.")
  if [ "$(setting on_compaction)" = true ] && once compaction; then
    texts+=("This orchestrator session was compacted: run mix lagrange.loop brief --orchestrator before any other loop call, then mix lagrange.loop handoff --reason compaction --next \"<the next step>\", $resume")
  fi
  if [ -n "$window" ] && once "window-due-$window"; then
    texts+=("Window $window ended with a compaction: run mix lagrange.loop brief --orchestrator first, then $close")
  fi
  ;;
PostToolUse)
  transcript=$(field transcript_path)
  [ -n "$transcript" ] && [ -f "$transcript" ] || exit 0
  tokens=$(tail -n 200 "$transcript" 2>/dev/null |
    jq -R -s -r '[split("\n")[] | (try fromjson catch null) | select(type == "object" and .type == "assistant")]
      | last // {} | .message.usage // null
      | if type == "object" then ((.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0)) else "" end' \
      2>/dev/null) || exit 0
  case "$tokens" in "" | *[!0-9]*) exit 0 ;; esac
  limit=$(setting context_tokens)
  case "$limit" in "" | *[!0-9]*) ;; *)
    if [ "$tokens" -ge "$limit" ] && once context; then
      texts+=("This orchestrator session holds $tokens tokens of $limit: run mix lagrange.loop handoff --reason context --next \"<the next step>\", $resume")
    fi
    ;;
  esac
  size=$(setting window_tokens)
  case "$size" in "" | *[!0-9]*) ;; *)
    if [ -n "$window" ] && [ $((tokens - opened)) -ge "$size" ] && once "window-due-$window"; then
      texts+=("Window $window is due: the context grew $((tokens - opened)) tokens of $size since it opened: $close")
    fi
    ;;
  esac
  ;;
esac

[ "${#texts[@]}" -gt 0 ] || exit 0
text=$(printf '%s\n' "${texts[@]}")
say "${text%$'\n'}"
exit 0
