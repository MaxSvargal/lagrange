# SCR-001: contract.yaml types `SignalReceipt` `prune` as a generic action, but the receipt prunes with a destroy and a wrapper action

## Trigger

Signature: contradiction
Criterion: resource:Lagrange.Outbox.SignalReceipt/action:prune
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> ```yaml
>       - name: prune
>         operation: added
>         type: action
> ```

## Why the loop cannot satisfy it

`mix gatehouse.openspec.ash_verify route-effects-by-commit-point --strict`
reports `resource:Lagrange.Outbox.SignalReceipt/action:prune` as declared
but not matching the contract (`type: destroy`, argument `cutoff`, nothing
accepted). The resource declares `prune` as `destroy :prune`, which removes
the receipts recorded before a `cutoff` argument that defaults to the
outbox retention, and declares `action :prune_expired`, the generic action
the `:prune` schedule calls. The contract names one action `prune` of type
`action`, which neither of the two is: a destroy cannot become a generic
action without dropping the `cutoff` filter, and the generic action carries
another name. The task text (2.2: "`:prune` at the outbox retention") and
the design (receipts "are pruned with the outbox retention") fit the
implementation; only the contract's type and missing second action differ.

## Fault layer

Contract

The behavior in `design.md` and the scenarios of `platform/FR-121` is the
same under both. The contract's action list is an inventory that names the
wrong type and omits `prune_expired`.

## Proposed replacement

> ```yaml
>       - name: prune
>         operation: added
>         type: destroy
>       - name: prune_expired
>         operation: added
>         type: action
> ```

## Behavior change?

**NO**

The code is unchanged. Receipts are removed at the same age by the same
scheduled worker; only the contract's inventory of the two actions changes
to match what the resource declares and the task text already says.

## Blast radius

contained
Capabilities affected: platform

## Downstream regeneration required

- [x] contract.yaml
- [ ] specs/<capability>/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for platform/FR-121

## Alternatives considered

Changing the resource so `prune` is a generic action and `prune_expired`
goes away: rejected, because the destroy with a `cutoff` argument is what
lets a test prune at a chosen age without waiting out the retention, and
the `:prune` schedule, its worker module name and the extension test already
rely on both names.
