"""The host ledger, which the host's converge writes last and a tenant's reads first (deployment/FR-202, deployment/FR-230, deployment/FR-231)."""

import json

NUMBERS = ("index", "slots", "epmd_port", "subid_start")


def lagrange_host_ledger_rows(allocation, parts=None):
    """Each tenant's allocated row by name, as the ledger holds it, with the contract of
    each edge part it names under `contracts` (deployment/FR-236)."""
    rows = {}
    for row in allocation:
        held = {key: value for key, value in row.items() if key != "name"}
        contracts = {
            ext: (parts or {})[ext]["contract"]
            for ext in row.get("extensions") or []
            if "contract" in (parts or {}).get(ext, {})
        }
        if contracts:
            held["contracts"] = contracts
        rows[row["name"]] = held
    return rows


def _shown(contract, field):
    return json.dumps(contract[field], sort_keys=True) if field in contract else "none"


def lagrange_host_contract_refusal(ledger, products, parts, path):
    """Why a tenant's pin breaks a contract its ledger row holds, or an empty text.

    The host writes each edge part's contract into the row of the tenant naming it, and the
    tenant's pin declares the same part; the first differing field stops the converge.
    """
    for name in products:
        held = ledger.get("tenants", {}).get(name, {}).get("contracts", {})
        for ext, contract in sorted(held.items()):
            declared = parts.get(ext, {}).get("contract", {})
            for field in sorted(set(contract) | set(declared)):
                if contract.get(field) != declared.get(field):
                    return (
                        f"{name}'s row in {path} holds {ext}'s {field} {_shown(contract, field)}, and this pin "
                        f"declares {_shown(declared, field)}: a contract changes only with the host contract, so "
                        f"converge the host repo at this pin's Lagrange, or move {name}'s pin to the host's"
                    )
    return ""


def _subids(subuid):
    starts = {}
    for line in subuid.splitlines():
        fields = line.split(":")
        if len(fields) == 3 and fields[1].isdigit():
            starts[fields[0]] = int(fields[1])
    return starts


def _numbers(row, keys):
    parts = []
    for key in keys:
        if key == "slots":
            parts += [f"slot {name} {slot['port_base']}/{slot['dist_port']}" for name, slot in sorted(row["slots"].items())]
        elif key != "index":
            parts.append(f"{key} {row[key]}")
    return ", ".join(parts)


def lagrange_host_ledger_adopt(ledger, allocation, host, subuid, removed, path):
    """Why the ledger held here cannot become this allocation's, or an empty text.

    A host-form ledger must name this host and hold each tenant at its declared index. An
    owner-form ledger is adopted when every row it holds, and every tenant's line in
    /etc/subuid, has the numbers that tenant's index allocates. A held tenant the declaration
    drops must be retired through lagrange_products_removed, or its row would vanish while it serves.
    """
    if "tenants" in ledger and ledger["host"] != host:
        return f"{path} names the host {ledger['host']}, and this declaration is {host}: check the address"

    held = ledger.get("tenants", ledger.get("products", {}))
    dropped = sorted(set(held) - {row["name"] for row in allocation} - set(removed))
    if dropped:
        name = dropped[0]
        return (
            f"{name} has a row in {path}, and this declaration does not list it: declare {name} again, "
            f"or retire it by adding {name} to lagrange_products_removed"
        )
    lines = _subids(subuid)
    for row in allocation:
        name = row["name"]
        was = dict(held.get(name, {}))
        if name in lines:
            was.setdefault("subid_start", lines[name])
        keys = [key for key in NUMBERS if key in was]
        if all(was[key] == row[key] for key in keys):
            continue
        if "index" in was and was["index"] != row["index"]:
            return (
                f"{name} holds index {was['index']} in {path} ({_numbers(was, keys)}), and the declaration gives "
                f"index {row['index']} ({_numbers(row, keys)}): a tenant keeps its index while it has a row, "
                f"so retire {name} first and declare it again to move it"
            )
        return (
            f"{name} holds {_numbers(was, keys)} on this host, and index {row['index']} allocates "
            f"{_numbers(row, keys)}: adopting would move a serving tenant, so give {name} the index whose numbers it holds"
        )
    return ""


def lagrange_host_refusal(ledger, products, host, removed, path):
    """Why a tenant's converge stops before any change, or an empty text."""
    converge = f"converge the host repo that declares {host} first"
    if removed:
        return (
            f"a tenant removes nothing: retire {', '.join(removed)} in {host}'s declaration, "
            "its lagrange_tenants and lagrange_products_removed, and converge the host repo"
        )
    if not ledger:
        return f"{path} does not exist: {converge}"
    if "tenants" not in ledger:
        return f"{path} is in the owner form, written by {ledger.get('owner')}: {converge}, which adopts it"
    if ledger["host"] != host:
        return f"this inventory names the host {host}, and {path} names {ledger['host']}: check the address, or {converge}"
    for name in products:
        if name not in ledger["tenants"]:
            return f"{path} has no row for {name}: add {name} to lagrange_tenants and {converge}"
    return ""


class FilterModule:
    def filters(self):
        return {
            "lagrange_host_contract_refusal": lagrange_host_contract_refusal,
            "lagrange_host_ledger_adopt": lagrange_host_ledger_adopt,
            "lagrange_host_ledger_rows": lagrange_host_ledger_rows,
            "lagrange_host_refusal": lagrange_host_refusal,
        }
