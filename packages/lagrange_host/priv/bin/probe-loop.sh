#!/bin/sh
# Read-only probe of one loop account (deployment/FR-251), sent over ssh by
# `mix host.probe --loop` and run as that account through `sudo -n lagrange-as ACCOUNT`:
#   sh -c "$(cat probe-loop.sh)" probe ACCOUNT FLOOR DBPORT SPEC...
# It prints one `ok|warn|fail ACCOUNT:ITEM DETAIL` row per item and changes nothing.
# It reads the clone and the host profile under the account's home and nothing
# else there (the plugin lists under ~/.claude/plugins included), and runs one agent CLI command, `claude auth status --json`, once per Claude account.
acct=$1
floor=$2
dbport=$3
shift 3

row() { printf '%s %s:%s %s\n' "$1" "$acct" "$2" "$3"; }
head1() { sed -n '1p'; }
home_path() {
  rest=${1#\~/}
  if [ "$rest" != "$1" ]; then printf '%s/%s' "$HOME" "$rest"; else printf '%s' "$1"; fi
}

# The engine socket of the account: the host profile's docker_host, else the account's rootless default.
docker_host() {
  profile="$HOME/.config/lagrange/loop_host.exs"
  found=$(sed -n 's/.*docker_host: *"\([^"]*\)".*/\1/p' "$profile" 2>/dev/null | head1)
  if [ -n "$found" ]; then printf '%s' "$found"; else printf 'unix:///run/user/%s/docker.sock' "$(id -u)"; fi
}

# Starts a browser once, headless on a blank page: a shared library the host lacks fails it at load, and a sandbox
# AppArmor denies fails it at its first namespace.
start_headless() {
  if command -v timeout >/dev/null 2>&1; then
    out=$(timeout 30 "$2" --headless --dump-dom about:blank 2>&1 >/dev/null)
  else
    out=$("$2" --headless --dump-dom about:blank 2>&1 >/dev/null)
  fi
  rc=$?
  libs=$(printf '%s\n' "$out" | sed -n 's/.*error while loading shared libraries: \([^:]*\):.*/\1/p' | tr '\n' ' ')
  if [ "$rc" -eq 0 ]; then
    row ok "$1" "$(basename "$2") starts headless"
  elif [ -n "$libs" ]; then
    row fail "$1" "$(basename "$2") lacks the shared libraries ${libs% }; the converge installs lagrange_loop_browser_packages"
  elif printf '%s' "$out" | grep -q -i -e 'sandbox' -e 'namespace'; then
    row fail "$1" "$(basename "$2") is denied its sandbox; the converge loads its AppArmor profile: $(printf '%s' "$out" | tail -n 1)"
  else
    row fail "$1" "$(basename "$2") exited $rc: $(printf '%s' "$out" | tail -n 1)"
  fi
}

for spec; do
  IFS='|' read -r kind a b c d <<EOS
$spec
EOS
  case "$kind" in
    tool)
      # a=exe b=needle c=pin d=command
      if ! command -v "$a" >/dev/null 2>&1; then
        row fail "$a" "$a is not on the PATH of $acct; the pin is $c"
        continue
      fi
      out=$(eval "$d" 2>&1)
      rc=$?
      if [ "$rc" -ne 0 ]; then
        row fail "$a" "$d failed: $(printf '%s' "$out" | head1); the pin is $c"
      elif printf '%s\n' "$out" | grep -F -- "$b" >/dev/null 2>&1; then
        row ok "$a" "$c"
      else
        row fail "$a" "reported $(printf '%s' "$out" | head1), the pin is $c"
      fi
      ;;
    inotify)
      if ! command -v inotifywait >/dev/null 2>&1; then
        row fail inotifywait "inotifywait is not on the PATH of $acct"
      else
        row ok inotifywait "on the PATH"
      fi
      watches=$(cat "${LAGRANGE_PROC:-/proc}/sys/fs/inotify/max_user_watches" 2>&1)
      case "$watches" in
        '' | *[!0-9]*) row fail inotify-watches "fs.inotify.max_user_watches did not read as a number: $watches" ;;
        *)
          if [ "$watches" -lt "$floor" ]; then
            row fail inotify-watches "fs.inotify.max_user_watches is $watches, below the floor $floor"
          else
            row ok inotify-watches "$watches, floor $floor"
          fi
          ;;
      esac
      ;;
    bwrap)
      if err=$(bwrap --unshare-user --ro-bind / / /bin/true 2>&1); then
        row ok bwrap "creates a user namespace"
      else
        row fail bwrap "bwrap cannot create a user namespace: $(printf '%s' "$err" | head1); check kernel.apparmor_restrict_unprivileged_userns and the AppArmor profile"
      fi
      ;;
    database)
      # a=database
      if err=$(psql -p "$dbport" -d "$a" -tAc 'select 1' 2>&1); then
        row ok database "$a answers"
      else
        row fail database "$a does not answer: $(printf '%s' "$err" | head1)"
      fi
      ;;
    mirror)
      # a=name b=path
      if ! err=$(git ls-remote "$b" 2>&1); then
        row fail "mirror:$a" "git ls-remote $b failed: $(printf '%s' "$err" | head1)"
      elif [ -z "$err" ]; then
        row warn "mirror:$a" "$b holds no branch yet; push one to it"
      else
        row ok "mirror:$a" "$b answers"
      fi
      ;;
    clone)
      # a=name b=path
      path=$(home_path "$b")
      if [ ! -d "$path/.git" ]; then
        row fail "clone:$a" "$path is not a checkout"
      elif [ ! -e "$HOME/.local/state/lagrange/loop_setup.$a" ]; then
        row warn "clone:$a" "$path has had no successful setup yet"
      else
        lock=$path/mix.lock
        profile=$HOME/.config/lagrange/loop_host.exs
        stamp=$(cat "$HOME/.local/state/lagrange/loop_setup.$a" 2>/dev/null)
        if [ -r "$lock" ] && [ -r "$profile" ] && command -v sha256sum >/dev/null 2>&1 &&
          [ "$stamp" != "$(printf '%s %s %s\n' "$(sha256sum < "$lock")" "$(sha256sum < "$profile")" "$(git -C "$path" rev-parse HEAD 2>/dev/null || echo none)")" ]; then
          row warn "clone:$a" "$path has changed since its last successful setup; the next converge runs it again"
        else
          row ok "clone:$a" "$path, set up"
        fi
      fi
      ;;
    skill)
      # a=repo b=path c=skill name
      path=$(home_path "$b")
      [ -d "$path/.git" ] || continue
      if [ -f "$path/.claude/skills/$c/SKILL.md" ]; then
        row ok "skill:$a" "$c is under .claude/skills/"
        continue
      fi
      # The loop links the pinned platform's copy into each slot that has none (coding-loop/FR-10459).
      pinned=""
      for p in packages/gatehouse_openspec deps/gatehouse_openspec deps/lagrange/packages/gatehouse_openspec; do
        [ -d "$path/$p/priv/claude_plugin/skills" ] || continue
        [ ! -f "$path/$p/priv/claude_plugin/skills/$c/SKILL.md" ] || pinned="$p"
        break
      done
      if [ -n "$pinned" ]; then
        row ok "skill:$a" "$c is the pinned platform's in $pinned, which the loop links into each slot"
        continue
      fi
      plugins="$HOME/.claude/plugins/installed_plugins.json"
      [ -z "${CLAUDE_CONFIG_DIR:-}" ] || plugins="$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json"
      found=$(python3 -I -c '
import json, os, sys
path, skill, plugins = sys.argv[1:4]
def load(p):
    try:
        with open(p) as h:
            d = json.load(h)
    except (OSError, ValueError):
        return {}
    return d if isinstance(d, dict) else {}
enabled = {}
for name in ("settings.json", "settings.local.json"):
    enabled.update(load(os.path.join(path, ".claude", name)).get("enabledPlugins") or {})
installed = load(plugins).get("plugins") or {}
for key, on in enabled.items():
    entry = installed.get(key)
    entry = entry[0] if isinstance(entry, list) and entry else entry
    root = entry.get("installPath") if isinstance(entry, dict) else None
    if on is True and root:
        for base, _, files in os.walk(root):
            if base.endswith("/skills/" + skill) and "SKILL.md" in files:
                print(key)
                sys.exit(0)
' "$path" "$c" "$plugins" 2>/dev/null)
      if [ -n "$found" ]; then
        row ok "skill:$a" "$c is provided by the installed plugin $found"
      else
        row fail "skill:$a" "no skill $c under $path/.claude/skills/, in an installed plugin the checkout's settings enable or in the pinned platform under deps/; the next converge installs the plugins of the checkout's marketplace"
      fi
      ;;
    docker)
      host=$(docker_host)
      if ! out=$(DOCKER_HOST="$host" docker info --format '{{.SecurityOptions}}' 2>&1); then
        row fail docker "docker at $host does not answer: $(printf '%s' "$out" | head1); the user unit docker.service of $acct"
      else
        case "$out" in
          *rootless*) row ok docker "rootless at $host" ;;
          *) row fail docker "docker at $host is not rootless: $out" ;;
        esac
      fi
      ;;
    buildx)
      host=$(docker_host)
      if out=$(DOCKER_HOST="$host" docker buildx version 2>&1); then
        row ok buildx "$(printf '%s' "$out" | head1)"
      else
        row fail buildx "docker buildx version failed at $host: $(printf '%s' "$out" | head1)"
      fi
      ;;
    exe)
      # a=executable
      if command -v "$a" >/dev/null 2>&1; then
        row ok "$a" "on the PATH"
      else
        row fail "$a" "$a is not on the PATH of $acct"
      fi
      ;;
    archive)
      # a=archive name, read from the account's own ~/.mix as the loop unit and the converge read it
      if env -u MIX_HOME -u MIX_ARCHIVES mix archive 2>&1 | grep -F -- "$a-" >/dev/null 2>&1; then
        row ok "$a" "the Hex archive is installed"
      else
        row fail "$a" "$acct holds no $a archive in mix archive"
      fi
      ;;
    test-server)
      if [ -n "${LAGRANGE_TEST_DATABASE_URL:-}" ]; then
        row warn test-server "LAGRANGE_TEST_DATABASE_URL is set for $acct; no gate reads it, remove it"
      else
        row ok test-server "no variable names a test server"
      fi
      ;;
    unit)
      # a=repo b=path c=watch
      name=lagrange-loop-$(basename "$b" | sed 's/[^A-Za-z0-9_-][^A-Za-z0-9_-]*/-/g')
      state=$(XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" systemctl --user is-active "$name.service" 2>&1 | head1)
      if [ "$state" = active ]; then
        row ok "unit:$a" "$name.service is active"
      elif [ "$c" = true ]; then
        row fail "unit:$a" "$name.service is ${state:-inactive} but the row asks for watch; the next converge enables it"
      else
        row warn "unit:$a" "$name.service is ${state:-inactive}; set watch on the account's row to run the loop"
      fi
      ;;
    proof)
      # a=repo b=mirror: the whole proof's service runs on the mirror, its timer linked only on a set schedule (deployment/FR-295)
      shown=$(XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" systemctl --user show lagrange-green-full.service timers.target -p LoadState -p ExecStart -p Wants 2>&1)
      service=$(printf '%s\n' "$shown" | awk 'BEGIN { RS = "" } NR == 1')
      wants=$(printf '%s\n' "$shown" | awk 'BEGIN { RS = "" } NR == 2' | sed -n 's/^Wants=//p')
      named=$(printf '%s\n' "$service" | sed -n 's/^ExecStart=//p' | tr -s ' ;' '\n' | grep '\.git$' | sort -u | tr '\n' ' ' | sed 's/ $//')
      if printf '%s\n' "$service" | grep -q '^LoadState=not-found'; then
        row fail "proof:$a" "lagrange-green-full.service is absent; the next converge writes it"
      elif ! printf ' %s ' "$named" | grep -qF " $b "; then
        row fail "proof:$a" "lagrange-green-full.service runs on ${named:-no mirror}, not $b; the next converge rewrites it"
      elif printf ' %s ' "$wants" | grep -qF ' lagrange-green-full.timer '; then
        row ok "proof:$a" "lagrange-green-full.service proves $b and its timer is linked"
      else
        row ok "proof:$a" "lagrange-green-full.service proves $b; no nightly timer (lagrange_loop_green_full_schedule is empty)"
      fi
      ;;
    source)
      # a=record b=commit c=ref (deployment/FR-476)
      if [ ! -r "$a" ]; then
        row warn lagrange "$a holds no record of the Lagrange revision this host was converged from; mix host.converge --check lists what a converge from $b ($c) would change"
        continue
      fi
      hc=$(sed -n 's/^commit //p' "$a" | head1)
      hr=$(sed -n 's/^ref //p' "$a" | head1)
      ht=$(sed -n 's/^tags //p' "$a" | head1)
      if [ -n "$hc" ] && [ "$hc" = "$b" ]; then
        row ok lagrange "$hc ($hr), tags ${ht:-all}"
      else
        row warn lagrange "converged from ${hc:-no commit} ($hr) with tags ${ht:-all}; this repository converges from $b ($c): mix host.converge --check lists the files that differ"
      fi
      ;;
    browser)
      # a=the headless shell's path under the home, a wildcard for the Playwright revision (deployment/FR-499).
      # Started once, headless on a blank page: a shared library the host lacks fails it at load.
      shell=
      for found in $HOME/$a; do [ -x "$found" ] && shell=$found; done
      if [ -z "$shell" ]; then
        row warn browser "the Playwright browser is not installed yet for $acct; lagrange-browser installs it on the next setup or gate run"
        continue
      fi
      start_headless browser "$shell"
      ;;
    headless)
      # a=the command a row's headless_browser links onto the PATH (deployment/FR-1610).
      if ! shell=$(command -v "$a"); then
        row fail "headless:$a" "$a is not on the PATH of $acct; the converge installs the row's headless_browser"
        continue
      fi
      start_headless "headless:$a" "$shell"
      ;;
    agent)
      cfg=$(home_path "$b")
      if ! command -v claude >/dev/null 2>&1; then
        row fail "agent-cli:$a" "claude is not on the PATH of $acct"
      elif out=$(if [ -n "$b" ]; then CLAUDE_CONFIG_DIR=$cfg claude auth status --json; else env -u CLAUDE_CONFIG_DIR claude auth status --json; fi 2>&1) &&
        printf '%s' "$out" | grep -E '"loggedIn"[[:space:]]*:[[:space:]]*true' >/dev/null 2>&1; then
        row ok "agent-cli:$a" "signed in"
      elif [ -n "$b" ]; then
        row fail "agent-cli:$a" "the agent CLI account $a is signed out in $cfg"
      else
        row fail "agent-cli:$a" "the agent CLI account $a is signed out"
      fi
      ;;
  esac
done
