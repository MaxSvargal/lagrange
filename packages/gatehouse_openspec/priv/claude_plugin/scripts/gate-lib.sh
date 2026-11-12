#!/usr/bin/env bash
# Shared by precommit.sh, background-gate.sh and gate-worker.sh
# (testing/FR-1033). Sourced, never run.

# The directory each `git ... commit` of a Bash command commits in, one per
# line (verification/FR-1050): its -C options applied in order, each relative
# to the one before, from $2, the hook's cwd. Parsing is approximate: words
# split on blanks outside quotes, commands on ; & | ( ) and newlines.
commit_dirs() {
  local cwd=${2:-$PWD}
  case "$1" in *commit*) ;; *) return 0 ;; esac
  printf '%s' "$1" | awk -v cwd="$cwd" -v home="${HOME:-}" '
    function flush() {
      if (tok != "" || quoted) words[n++] = tok
      tok = ""; quoted = 0
    }
    function resolve(base, path,    parts, out, k, m, j, seg, abs) {
      if (path == "") return base
      if (path == "~") path = home
      else if (substr(path, 1, 2) == "~/") path = home substr(path, 2)
      abs = substr(path, 1, 1) == "/" ? path : base "/" path
      m = split(abs, parts, "/")
      k = 0
      for (j = 1; j <= m; j++) {
        seg = parts[j]
        if (seg == "" || seg == ".") continue
        if (seg == "..") { if (k > 0) k--; continue }
        out[++k] = seg
      }
      abs = ""
      for (j = 1; j <= k; j++) abs = abs "/" out[j]
      return abs == "" ? "/" : abs
    }
    { text = text (NR > 1 ? "\n" : "") $0 }
    END {
      n = 0; tok = ""; quoted = 0; q = ""
      len = length(text)
      for (i = 1; i <= len; i++) {
        c = substr(text, i, 1)
        if (q == "\047") { if (c == "\047") q = ""; else tok = tok c; continue }
        if (q == "\"") {
          if (c == "\\" && i < len) { i++; tok = tok substr(text, i, 1); continue }
          if (c == "\"") q = ""; else tok = tok c
          continue
        }
        if (c == "\047" || c == "\"") { q = c; quoted = 1; continue }
        if (c == "\\" && i < len) { i++; c = substr(text, i, 1); if (c != "\n") tok = tok c; continue }
        if (c == " " || c == "\t") { flush(); continue }
        if (index(";&|()\n", c)) { flush(); words[n++] = SUBSEP; continue }
        tok = tok c
      }
      flush()

      start = 1
      for (i = 0; i < n; i++) {
        w = words[i]
        if (w == SUBSEP) { start = 1; continue }
        if (!start) continue
        if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) continue
        if (w ~ /^(!|\{|if|then|else|elif|do|while|until|time|command|exec|nohup|env)$/) continue
        start = 0
        if (w != "git" && w !~ /\/git$/) continue
        dir = resolve("/", cwd)
        for (i++; i < n && words[i] != SUBSEP; i++) {
          w = words[i]
          if (w == "-C") {
            if (i + 1 < n && words[i + 1] != SUBSEP) dir = resolve(dir, words[++i])
            continue
          }
          if (w == "-c" || w ~ /^--(git-dir|work-tree|namespace|super-prefix|config-env)$/) { i++; continue }
          if (w ~ /^-/) continue
          if (w == "commit") print dir
          break
        }
        i--
      }
    }'
}

# The nearest directory at or above each line of stdin holding .gatehouse.exs,
# once each; a line with none prints nothing.
gated_roots() {
  local dir
  while IFS= read -r dir; do gated_root "$dir"; done | awk '!seen[$0]++'
}

# The nearest directory at or above $1 holding .gatehouse.exs; fails when none.
gated_root() {
  local dir=$1
  while [ "$dir" != / ] && [ ! -f "$dir/.gatehouse.exs" ]; do dir=$(dirname "$dir"); done
  [ -f "$dir/.gatehouse.exs" ] && printf '%s\n' "$dir"
}

# The verdict record every worktree of the checkout shares (Gatehouse.Verdicts).
verdict_record() {
  local common
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  printf '%s\n' "$common/gatehouse/verdicts.jsonl"
}

# The last `gate` verdict on `tree` in `record`, as one JSON line, or nothing.
last_verdict() {
  local record=$1 tree=$2 gate=$3
  [ -f "$record" ] || return 0
  jq -cnR --arg tree "$tree" --arg gate "$gate" \
    '[inputs | fromjson? // empty | select(.tree == $tree and .gate == $gate)] | last // empty' "$record"
}

# Whether `tree` holds a verdict the commit gate need not earn again: a red
# one, or a green one while no tracked file of $1 differs from the index
# (testing/FR-1113). Prints `precommit: passed on tree <short>` for a green one.
verdict_stands() {
  local dir=$1 record=$2 tree=$3 verdict
  verdict=$(last_verdict "$record" "$tree" precommit)
  [ -n "$verdict" ] || return 1
  if [ "$(jq -r '.status' <<<"$verdict")" = ok ]; then
    git -C "$dir" diff --quiet 2>/dev/null || return 1
    printf 'precommit: passed on tree %s\n' "${tree:0:12}"
  fi
  return 0
}

# The base ref a hook compares against, from the platform (testing/FR-1216):
# `mix gatehouse.base --ref` in checkout $1 reads --base, GATEHOUSE_BASE, the
# `base:` of .gatehouse.exs, then main. A hook calls this and reads no variable
# of its own, so a stale environment cannot move the base. Prints nothing
# when the command is missing or fails; the caller then does not guess.
gate_base() {
  (cd "$1" && mix gatehouse.base --ref 2>/dev/null) || true
}
