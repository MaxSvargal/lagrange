"""The release environment over a variable's rename (deployment/FR-123)."""

import re

ASSIGNMENT = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$")
MARKER = "# lagrange_env_overlap "


def _values(lines):
    return dict(match.groups() for match in map(ASSIGNMENT.match, lines) if match)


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

    def value(name):
        return written.get(name) or existing.get(name) or ""

    carried = {}
    for rename in renames:
        carried[rename["new"]] = carried.get(rename["new"]) or value(rename["new"]) or value(rename["old"])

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


class FilterModule:
    def filters(self):
        return {"lagrange_env_overlap": lagrange_env_overlap}
