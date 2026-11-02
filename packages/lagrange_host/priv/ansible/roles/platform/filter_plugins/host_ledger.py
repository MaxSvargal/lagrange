"""What a converge reads from the host ledger before any change (deployment/FR-202, deployment/FR-206)."""

MAPPER_DEFAULT = 4369


def _slots(row, table):
    return row.get("slots") or table


def _mapper(row):
    return row.get("epmd_port", MAPPER_DEFAULT)


def _claims(name, row, table, shared):
    """Each port a row claims, as (port, claimant, whether it may be shared with a product of the same inventory)."""
    for slot in _slots(row, table).values():
        for port in range(slot["port_base"], slot["port_base"] + 6):
            yield port, name, False
        yield slot["dist_port"], name, False
    yield _mapper(row), name, shared


def lagrange_host_port_clashes(products, others, table, reserved):
    """Each port two claimants hold, as text naming both. Products of one inventory may share a port mapper."""
    held = {}
    for row in reserved:
        held.setdefault(row["port"], []).append((row["claimant"], False))
    for name, row, shared in [(r["name"], r, True) for r in products] + [(n, r, False) for n, r in others]:
        for port, claimant, may_share in _claims(name, row, table, shared):
            held.setdefault(port, []).append((claimant, may_share))

    clashes = []
    for port, claims in sorted(held.items()):
        names = list(dict.fromkeys(claimant for claimant, _ in claims))
        if len(names) > 1 and not all(may_share for _, may_share in claims):
            clashes.append(f"{' and '.join(names)} both claim port {port}")
    return clashes


def _guest_refusal(ledger, owner, rows, removed, table, reserved, path):
    if removed:
        return (
            f"a guest removes nothing: name {', '.join(removed)} in lagrange_products_removed "
            f"of the owner's inventory ({owner}'s)"
        )
    if not ledger:
        return f"{path} does not exist: converge the owner {owner} with this product's row first"
    if ledger["owner"] != owner:
        return f"this inventory names the owner {owner}, and {path} names {ledger['owner']}"

    for row in rows:
        name = row["name"]
        held = ledger["products"].get(name)
        if held is None:
            return f"{path} has no row for {name}: add it to {owner}'s lagrange_host_guests and converge {owner} first"
        if held["slots"] != _slots(row, table):
            return f"{name}'s slots here are {_slots(row, table)}, and {path} holds {held['slots']}"
        if held["epmd_port"] != _mapper(row):
            return f"{name}'s epmd_port here is {_mapper(row)}, and {path} holds {held['epmd_port']}"

    own = {row["name"] for row in rows}
    others = [(name, held) for name, held in ledger["products"].items() if name not in own]
    clashes = lagrange_host_port_clashes(rows, others, table, reserved)
    return "; ".join(clashes)


def _owner_refusal(ledger, product, rows, guests, table, reserved, path):
    if ledger and ledger["owner"] != product:
        return f"{path} names {ledger['owner']} as this host's owner, so {product} cannot list guests here"
    return "; ".join(lagrange_host_port_clashes(rows, [(row["name"], row) for row in guests], table, reserved))


def lagrange_host_ledger_rows(rows, table, db_connections):
    """The ledger's row per product, which holds what another product's converge compares and sums."""
    return {
        row["name"]: {
            "slots": _slots(row, table),
            "epmd_port": _mapper(row),
            "db_connections": row.get("db_connections", db_connections),
        }
        for row in rows
    }


def lagrange_host_refusal(ledger, product, owner, guests, rows, removed, table, reserved, path):
    """Why this converge stops before any change, or an empty text."""
    if owner and guests:
        return f"this inventory sets both lagrange_host_owner ({owner}) and lagrange_host_guests: a product owns the host or is its guest"

    if ledger and ledger["owner"] in removed:
        kept = [name for name in ledger["products"] if name != ledger["owner"] and name not in removed]
        if kept:
            return f"{ledger['owner']} owns this host and {', '.join(kept)} is its guest: retire the guest first"

    if owner:
        return _guest_refusal(ledger, owner, rows, removed, table, reserved, path)
    if guests:
        return _owner_refusal(ledger, product, rows, guests, table, reserved, path)
    return ""


class FilterModule:
    def filters(self):
        return {
            "lagrange_host_ledger_rows": lagrange_host_ledger_rows,
            "lagrange_host_refusal": lagrange_host_refusal,
        }
