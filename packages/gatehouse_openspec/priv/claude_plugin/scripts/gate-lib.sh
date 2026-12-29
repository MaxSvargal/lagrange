#!/usr/bin/env bash
# Shared by the plugin's hook scripts (testing/FR-1033, verification/FR-1300).
# Sourced, never run.

# The awk functions that split a Bash command into words[0..n-1]: SEP between
# commands, OPEN and CLOSE for parentheses. D marks an unquoted `$`, B a `$( )`
# or a backquote. Parsing is approximate: words split on blanks outside
# quotes, commands on ; & | ( ) and newlines.
# shellcheck disable=SC2016
shell_words='
    function flush() {
      if (tok != "" || quoted) words[n++] = tok
      tok = ""; quoted = 0
    }
    # A $( ... ) from text position i, its parentheses balanced, kept as
    # written behind B; returns the position of its closing parenthesis.
    function subst(i,    depth, c) {
      tok = tok B "$("
      depth = 1
      for (i += 2; i <= len && depth > 0; i++) {
        c = substr(text, i, 1)
        if (c == "(") depth++
        else if (c == ")") depth--
        tok = tok c
      }
      return i - 1
    }
    function backquote(i,    e) {
      e = index(substr(text, i + 1), "`")
      if (e == 0) e = len - i + 1
      tok = tok B substr(text, i, e + 1)
      return i + e
    }
    { text = text (NR > 1 ? "\n" : "") $0 }
    function split_words(    i, c, q) {
      D = "\001"; B = "\002"
      SEP = SUBSEP; OPEN = SUBSEP "("; CLOSE = SUBSEP ")"
      n = 0; tok = ""; quoted = 0; q = ""
      len = length(text)
      for (i = 1; i <= len; i++) {
        c = substr(text, i, 1)
        if (q == "\047") { if (c == "\047") q = ""; else tok = tok c; continue }
        if (c == "$" && substr(text, i + 1, 1) == "(") { i = subst(i); continue }
        if (c == "`") { i = backquote(i); continue }
        if (c == "$") { tok = tok D; continue }
        if (q == "\"") {
          if (c == "\\" && i < len) { i++; tok = tok substr(text, i, 1); continue }
          if (c == "\"") q = ""; else tok = tok c
          continue
        }
        if (c == "\047" || c == "\"") { q = c; quoted = 1; continue }
        if (c == "\\" && i < len) { i++; c = substr(text, i, 1); if (c != "\n") tok = tok c; continue }
        if (c == " " || c == "\t") { flush(); continue }
        if (c == "(") { flush(); words[n++] = OPEN; continue }
        if (c == ")") { flush(); words[n++] = CLOSE; continue }
        if (index(";&|\n", c)) { flush(); words[n++] = SEP; continue }
        tok = tok c
      }
      flush()
    }
    function assignment(w) { return w ~ /^[A-Za-z_][A-Za-z0-9_]*=/ }
    # A word that stands before a command and is not one.
    function prefix(w) {
      return w ~ /^(!|\{|if|then|else|elif|do|while|until|time|command|exec|nohup|env|export)$/
    }
'

# Each command of the Bash command $1 as one line, its words joined by the
# unit separator and a newline in a word written as the record separator, past
# leading assignments and shell keywords.
command_words() {
  printf '%s' "$1" | awk "$shell_words"'
    END {
      split_words()
      line = ""
      for (i = 0; i <= n; i++) {
        w = i < n ? words[i] : SEP
        if (substr(w, 1, 1) == SUBSEP) { if (line != "") print line; line = ""; continue }
        if (line == "" && (assignment(w) || prefix(w))) continue
        gsub("\n", "\036", w); gsub(D, "$", w)
        line = line (line == "" ? "" : "\037") w
      }
    }'
}

# The directory each `git ... commit` of a Bash command commits in, one per
# line (verification/FR-1050): its -C options applied in order, each relative
# to the one before, from the directory the last `cd` or `pushd` before it
# moved to, else from $2, the hook's cwd. A `cd` inside `( ... )` ends with
# it. `$NAME` and `${NAME}` outside single quotes expand from an assignment
# (`NAME=value`, `export NAME=value`) earlier in the command, else from HOME.
# A directory still naming a variable, a `$( )` or a backquote prints as
# `unresolved:<the path as written>`.
commit_dirs() {
  local cwd=${2:-$PWD}
  case "$1" in *commit*) ;; *) return 0 ;; esac
  printf '%s' "$1" | awk -v cwd="$cwd" -v home="${HOME:-}" "$shell_words"'
    function unresolved(s) { return index(s, D) || index(s, B) }
    function shown(s) { gsub(D, "$", s); gsub(B, "", s); return s }
    # Expands each $NAME and ${NAME} marked by D from vars, then HOME; any
    # other reference keeps its marker.
    function expand(s,    out, p, rest, name, used, e) {
      out = ""
      while ((p = index(s, D)) > 0) {
        out = out substr(s, 1, p - 1)
        rest = substr(s, p + 1)
        name = ""; used = 0
        if (substr(rest, 1, 1) == "{") {
          e = index(rest, "}")
          if (e > 0) { name = substr(rest, 2, e - 2); used = e }
        } else if (match(rest, /^[A-Za-z_][A-Za-z0-9_]*/)) {
          name = substr(rest, 1, RLENGTH); used = RLENGTH
        }
        if (name != "" && (name in vars)) out = out vars[name]
        else if (name == "HOME" && home != "") out = out home
        else out = out D substr(rest, 1, used)
        s = substr(rest, used + 1)
      }
      return out s
    }
    function resolve(base, path,    parts, out, k, m, j, seg, abs) {
      if (path == "") return base
      if (path == "~") path = home
      else if (substr(path, 1, 2) == "~/") path = home substr(path, 2)
      abs = substr(path, 1, 1) == "/" ? path : base "/" path
      if (unresolved(path)) return path
      if (unresolved(abs)) return abs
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
    END {
      split_words()

      cur = resolve("/", cwd)
      depth = 0
      start = 1
      for (i = 0; i < n; i++) {
        w = words[i]
        if (w == SEP) { start = 1; continue }
        if (w == OPEN) { stack[++depth] = cur; start = 1; continue }
        if (w == CLOSE) { if (depth > 0) cur = stack[depth--]; start = 1; continue }
        if (!start) continue
        if (assignment(w)) {
          e = index(w, "=")
          vars[substr(w, 1, e - 1)] = expand(substr(w, e + 1))
          continue
        }
        if (prefix(w)) continue
        start = 0
        if (w == "cd" || w == "pushd") {
          path = home
          for (j = i + 1; j < n && substr(words[j], 1, 1) != SUBSEP; j++) {
            if (words[j] ~ /^-[LPe@]+$/) continue
            path = words[j] == "-" ? B "-" : expand(words[j])
            break
          }
          cur = resolve(cur, path)
          continue
        }
        if (w != "git" && w !~ /\/git$/) continue
        dir = cur
        for (i++; i < n && substr(words[i], 1, 1) != SUBSEP; i++) {
          w = words[i]
          if (w == "-C") {
            if (i + 1 < n && substr(words[i + 1], 1, 1) != SUBSEP) dir = resolve(dir, expand(words[++i]))
            continue
          }
          if (w == "-c" || w ~ /^--(git-dir|work-tree|namespace|super-prefix|config-env)$/) { i++; continue }
          if (w ~ /^-/) continue
          if (w == "commit") print (unresolved(dir) ? "unresolved:" shown(dir) : dir)
          break
        }
        i--
      }
    }'
}

# The nearest directory at or above each line of stdin holding .gatehouse.exs,
# once each; a line with none, or an `unresolved:` one, prints nothing.
gated_roots() {
  local dir
  while IFS= read -r dir; do
    case $dir in "" | unresolved:*) ;; *) gated_root "$dir" ;; esac
  done | awk '!seen[$0]++'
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
# An `inconclusive` row, a run only the environment failed, is no verdict
# (Gatehouse.Verdicts) unless $4 is `any`.
last_verdict() {
  local record=$1 tree=$2 gate=$3 any=${4:-}
  [ -f "$record" ] || return 0
  jq -cnR --arg tree "$tree" --arg gate "$gate" --arg any "$any" \
    '[inputs | fromjson? // empty
      | select(.tree == $tree and .gate == $gate and ($any == "any" or .status != "inconclusive"))]
      | last // empty' "$record"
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
  (cd "$1" && kit_export "$1" && mix gatehouse.base --ref 2>/dev/null) || true
}

# Whether checkout $1 is on a lane (testing/FR-2063): a branch that is not the
# base. A detached HEAD, or a base that cannot be read, is not a lane.
on_lane() {
  local base branch
  branch=$(git -C "$1" symbolic-ref -q --short HEAD 2>/dev/null) || return 1
  base=$(gate_base "$1")
  [ -n "$base" ] && [ -n "$branch" ] || return 1
  [ "$branch" != "$base" ] && [ "$branch" != "${base#origin/}" ]
}

# The kit checkout file of checkout $1 (verification/FR-1300): `lagrange-path`
# in its own git directory, one per worktree and never tracked.
kit_file() {
  local git_dir
  git_dir=$(git -C "$1" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
  printf '%s/lagrange-path\n' "$git_dir"
}

# The kit checkout that file names, when it names an existing directory.
# Fails with nothing printed when there is no file, and with status 2 when
# the file names no directory; the caller then keeps the inherited value.
kit_path() {
  local file kit
  file=$(kit_file "$1") || return 1
  [ -f "$file" ] || return 1
  kit=$(head -n 1 "$file")
  [ -n "$kit" ] && [ -d "$kit" ] || return 2
  printf '%s\n' "$kit"
}

# Exports LAGRANGE_PATH from checkout $1's kit file when it names a
# directory; every `mix` a hook runs in a checkout runs after this, in a
# subshell, so the value never reaches another checkout. Always succeeds.
kit_export() {
  local kit
  if kit=$(kit_path "$1"); then export LAGRANGE_PATH=$kit; fi
  return 0
}

# Runs `mix` with the arguments past $1 in checkout $1, on the deps and build
# its preparation used and with its own kit checkout (verification/FR-1300).
prepared_mix() (
  cd "$1" || exit 1
  prepared=_build/gatehouse_prepared
  if [ -f "$prepared" ]; then
    for var in MIX_DEPS_PATH MIX_BUILD_PATH; do
      value=$(sed -n "s/^$var=//p" "$prepared" | head -n 1)
      if [ -n "$value" ]; then export "$var=$value"; else unset "$var"; fi
    done
  fi
  kit_export "$1"
  shift
  mix "$@"
)

# Copies tree $1 to the absent $2 by gatehouse's one clone script
# (testing/FR-2057), found beside this plugin, in the project ($dir) or in the
# checkout holding $1. Quiet on success; fails with the reason on stderr.
clone_tree() {
  local base script out
  for base in "$(dirname "${BASH_SOURCE[0]}")/../../../.." \
    "${dir:-.}"/{packages,deps,deps/lagrange/packages} \
    "$(dirname "$1")"/{packages,deps,deps/lagrange/packages}; do
    script="$base/gatehouse/priv/bin/gatehouse-clone-tree"
    [ -x "$script" ] || continue
    out=$("$script" "$1" "$2" 2>&1) && return 0
    printf '%s\n' "$out" >&2
    return 1
  done
  echo "gatehouse-clone-tree not found; $1 was not copied" >&2
  return 1
}
