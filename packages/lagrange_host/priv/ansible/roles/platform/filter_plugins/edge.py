"""The edge the host assembles from the extensions' parts (deployment/FR-229, deployment/FR-236, deployment/FR-237)."""

import re


def _parts_of(row, parts):
    return [(ext, parts[ext]) for ext in row.get("extensions") or [] if ext in parts]


def lagrange_edge_file(ext, relative, roles_path):
    """The path of a part's template: `relative` under the extension's `priv/ansible`."""
    for root in roles_path:
        if re.search("/" + re.escape(ext) + "/priv/ansible/roles/?$", root):
            return root.rstrip("/") + "/../" + relative
    raise ValueError(f"{ext} is not on the roles path ({', '.join(roles_path)}), so its edge part cannot render")


def lagrange_edge_sites(rows, parts, roles_path):
    """Each site file the rows render, in import order, the catch-all last.

    A row renders its own site from the tenant template unless a part it names is a
    catch-all, which serves the row's domains itself. Each part with a site renders
    `<tenant>-<extension>.caddy`.
    """
    named, last = [], []
    for row in rows:
        held = _parts_of(row, parts)
        if not any(part.get("catch_all") for _, part in held):
            named.append({"file": f"{row['name']}.caddy", "src": "tenant-site.caddy.j2", "row": row})
        for ext, part in held:
            if "site" in part:
                site = {"file": f"{row['name']}-{ext}.caddy", "src": lagrange_edge_file(ext, part["site"], roles_path), "row": row}
                (last if part.get("catch_all") else named).append(site)
    return named + last


def lagrange_edge_globals(rows, parts):
    """The global options the parts the rows name need, each once."""
    wanted = []
    for row in rows:
        for _, part in _parts_of(row, parts):
            wanted += [name for name in part.get("globals", []) if name not in wanted]
    return wanted


def _tokens(text):
    out = []
    for line in text.splitlines():
        line = re.sub(r"(^|\s)#.*$", "", line).strip()
        if line:
            out.append(line)
    return out


def lagrange_caddyfile_refusal(text, wanted, path):
    """Why the machine Caddyfile cannot carry the tenants' sites, or an empty text.

    It holds one global options block and nothing else, and that block sets each option in
    `wanted`, written `option` or `option.sub` for a directive of its block (`servers.<name>`
    for a server it names).
    """
    lines = _tokens(text)
    if not lines or lines[0] != "{":
        return f"{path} does not open with a global options block; it holds global options only, and each tenant's site is rendered"
    depth, found, top = 0, set(), None
    for number, line in enumerate(lines):
        if depth == 0 and number > 0:
            return f"{path} defines {line.rstrip('{').strip()} after its global options; it holds global options only, and each tenant's site is rendered"
        opens, closes = line.count("{"), line.count("}")
        words = line.replace("{", " ").replace("}", " ").split()
        if depth == 1 and words:
            top = words[0]
            found.add(top)
        elif depth == 2 and words and top:
            found.add(f"{top}.{words[1] if top == 'servers' and words[0] == 'name' and len(words) > 1 else words[0]}")
        depth += opens - closes
    missing = [name for name in wanted if name not in found]
    if missing:
        return f"{path} sets no {', '.join(missing)}, which the tenants' edge parts need in its global options"
    return ""


def _strip(config, prefixes):
    if isinstance(config, dict):
        stripped = {key: _strip(value, prefixes) for key, value in config.items()}
        return {key: value for key, value in stripped.items() if value or not isinstance(value, (dict, list))}
    if isinstance(config, list):
        return [
            _strip(item, prefixes)
            for item in config
            if not (isinstance(item, dict) and any(str(item.get("@id", "")).startswith(p) for p in prefixes))
        ]
    return config


def _first_difference(live, want, path):
    if isinstance(live, dict) and isinstance(want, dict):
        for key in sorted(set(live) | set(want)):
            if key not in live or key not in want:
                return f"{path}/{key}"
            found = _first_difference(live[key], want[key], f"{path}/{key}")
            if found:
                return found
        return ""
    if isinstance(live, list) and isinstance(want, list):
        for index, (a, b) in enumerate(zip(live, want)):
            found = _first_difference(a, b, f"{path}/{index}")
            if found:
                return found
        return f"{path}/{min(len(live), len(want))}" if len(live) != len(want) else ""
    return "" if live == want else (path or "/")


def lagrange_edge_drift(live, adapted, prefixes):
    """The first JSON path where Caddy's live configuration, less each runtime namespace,
    differs from `caddy adapt` of /etc/caddy, or an empty text."""
    return _first_difference(_strip(live, prefixes), _strip(adapted, prefixes), "")


class FilterModule:
    def filters(self):
        return {
            "lagrange_caddyfile_refusal": lagrange_caddyfile_refusal,
            "lagrange_edge_drift": lagrange_edge_drift,
            "lagrange_edge_file": lagrange_edge_file,
            "lagrange_edge_globals": lagrange_edge_globals,
            "lagrange_edge_sites": lagrange_edge_sites,
        }
