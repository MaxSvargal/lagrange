"""The release environment over a variable's rename (deployment/FR-123)."""

import re
from urllib.parse import unquote

ASSIGNMENT = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$")
MARKER = "# lagrange_env_overlap "


class RenameConflict(ValueError):
    """Its text names variables and quotes no value, so the role shows it."""


def _values(lines):
    return dict(match.groups() for match in map(ASSIGNMENT.match, lines) if match)


def _carried(renames, written, existing):
    """The one value each new name takes, and the names of each group that holds several."""
    names = {}
    for rename in renames:
        names.setdefault(rename["new"], [rename["new"]]).append(rename["old"])

    carried = {}
    conflicts = {}
    for new, group in names.items():
        held = {name: written.get(name) or existing.get(name) for name in group}
        held = {name: value for name, value in held.items() if value}
        if len(set(held.values())) > 1:
            conflicts[new] = list(held)
        carried[new] = next(iter(held.values()), "")
    return carried, conflicts


def lagrange_env_overlap(rendered, renames, current, release):
    """The rendered file with each renamed variable under its new name.

    An old name the host's file holds stays beside the new one until the serving
    release changes. The file records the release the overlap started under, in a
    comment that systemd and bash both skip.
    """
    lines = rendered.splitlines()
    written = _values(lines)
    existing = _values(current.splitlines())
    started = next(
        (line[len(MARKER):] for line in current.splitlines() if line.startswith(MARKER)),
        None,
    )
    olds = [rename["old"] for rename in renames]

    carried, conflicts = _carried(renames, written, existing)
    if conflicts:
        held = "; ".join(
            f"{' and '.join(names)} hold different values for {new}"
            for new, names in conflicts.items()
        )
        raise RenameConflict(f"{held}; make them equal or delete the stale line, then converge again")

    kept = []
    for line in lines:
        match = ASSIGNMENT.match(line)
        name = match.group(1) if match else None
        if name in olds:
            continue
        kept.append(f"{name}={carried[name]}" if carried.get(name) else line)

    for new, held in carried.items():
        if held and new not in written:
            kept.append(f"{new}={held}")

    overlap = [rename for rename in renames if existing.get(rename["old"])]
    if overlap and started in (None, release):
        for rename in overlap:
            kept.append(f"{rename['old']}={carried[rename['new']]}")
        kept.append(MARKER + release)

    return "\n".join(kept) + "\n"


def lagrange_env_last(text):
    """The text with each name assigned once, at its last line (deployment/FR-279)."""
    lines = text.splitlines()
    last = {}
    for index, line in enumerate(lines):
        match = ASSIGNMENT.match(line)
        if match:
            last[match.group(1)] = index
    kept = [
        line
        for index, line in enumerate(lines)
        if not (match := ASSIGNMENT.match(line)) or last[match.group(1)] == index
    ]
    return "\n".join(kept) + "\n"


def lagrange_env_overlap_open(current):
    """Whether the host's file holds a rename's overlap."""
    return any(line.startswith(MARKER) for line in current.splitlines())


def _same(held, value):
    return held == value or ("://" in held and unquote(held) == unquote(value))


def _wins(name, value, secrets):
    if value is None:
        return "dropped"
    if name in secrets and not secrets[name]:
        return "generated"
    if name in secrets or any(secret and secret in unquote(value) for secret in secrets.values()):
        return "file"
    return "template"


def lagrange_env_differences(rendered, renames, current, secrets):
    """Each name of the host's file a converge would change, and what decides it. No value.

    A URL compares by its decoded form, which is how the release reads it.
    """
    written = _values(rendered.splitlines())
    existing = _values(current.splitlines())
    carried, conflicts = _carried(renames, written, existing)
    olds = {rename["old"] for rename in renames}

    rows = [{"name": new, "wins": "conflict", "held": held} for new, held in conflicts.items()]
    for name, held in existing.items():
        if not held or name in olds or name in conflicts:
            continue
        value = carried.get(name) or written.get(name)
        if value is None or not _same(held, value):
            rows.append({"name": name, "wins": _wins(name, value, secrets)})
    return sorted(rows, key=lambda row: row["name"])


class FilterModule:
    def filters(self):
        return {
            "lagrange_env_overlap": lagrange_env_overlap,
            "lagrange_env_overlap_open": lagrange_env_overlap_open,
            "lagrange_env_differences": lagrange_env_differences,
            "lagrange_env_last": lagrange_env_last,
        }
