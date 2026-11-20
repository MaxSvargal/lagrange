import json
import os
import subprocess
import sys

checkout, home = sys.argv[1], sys.argv[2]


def load(path):
    try:
        with open(path) as handle:
            data = json.load(handle)
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def same(a, b):
    return bool(a) and bool(b) and os.path.realpath(a) == os.path.realpath(b)


def claude(*args):
    done = subprocess.run(
        ["claude", "plugin", *args], cwd=home, capture_output=True, text=True, stdin=subprocess.DEVNULL
    )
    tail = (done.stderr or done.stdout).strip().splitlines()[-1:]
    return done.returncode == 0, " ".join(tail)


config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(home, ".claude")
state_path = os.path.join(config, ".claude.json") if os.environ.get("CLAUDE_CONFIG_DIR") else os.path.join(home, ".claude.json")
state = load(state_path)
project = (state.get("projects") or {}).get(checkout) or {}
if project.get("hasTrustDialogAccepted") is not True:
    state.setdefault("projects", {}).setdefault(checkout, {})["hasTrustDialogAccepted"] = True
    with open(state_path + ".tmp", "w") as handle:
        json.dump(state, handle, indent=2)
    os.replace(state_path + ".tmp", state_path)
    print("changed: %s is trusted" % checkout)

name = load(os.path.join(checkout, ".claude-plugin", "marketplace.json")).get("name")
if not name:
    sys.exit(0)

enabled = load(os.path.join(checkout, ".claude", "settings.json")).get("enabledPlugins") or {}
wanted = sorted(key for key, on in enabled.items() if on is True and key.rpartition("@")[2] == name)

known_path = os.path.join(config, "plugins", "known_marketplaces.json")
known = load(known_path).get(name)
known = known if isinstance(known, dict) else None
here = known is not None and same((known.get("source") or {}).get("path"), checkout)
moved = known is not None and not here

if not here:
    ok, tail = claude("marketplace", "add", checkout)
    if not ok:
        print("warning: the marketplace %s of %s was not added: %s" % (name, checkout, tail))
        sys.exit(0)
    if load(known_path).get(name) != known:
        print("changed: marketplace %s now points at %s" % (name, checkout))

head = subprocess.run(
    ["git", "-C", checkout, "rev-parse", "HEAD"], capture_output=True, text=True, stdin=subprocess.DEVNULL
).stdout.strip()


def recorded(entry):
    entry = entry[0] if isinstance(entry, list) and entry else entry
    return entry.get("gitCommitSha") if isinstance(entry, dict) else None


installed_path = os.path.join(config, "plugins", "installed_plugins.json")
installed = load(installed_path).get("plugins") or {}
for key in wanted:
    if not installed.get(key):
        verb = "install"
    elif moved or (head and recorded(installed[key]) not in (None, head)):
        verb = "update"
    else:
        continue
    before = installed.get(key)
    ok, tail = claude(verb, key)
    if ok:
        # An update that leaves the record as it was moved nothing: it is no change.
        if verb == "install" or (load(installed_path).get("plugins") or {}).get(key) != before:
            print("changed: %s %s" % (verb, key))
    else:
        print("warning: plugin %s was not %sed: %s" % (key, verb.rstrip("e"), tail))
