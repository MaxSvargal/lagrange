## Context

See proposal.md, Why. The fleet (`describe-the-host-fleet-in-one-file`, `deployment/FR-478` to `FR-481`) already derives every forward, key and seat from one file per host repository; this change adds the primary to that file rather than a second source.

## Evidence

- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:52`: every head but main and green is forced to each forward target.
- `packages/lagrange_host/lib/lagrange_host/fleet.ex`, `next/3` on the base: the chain is the product's hosts in row order; nothing marks a primary.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive` on the base: the one pre-receive hook every mirror gets judges message text only.
- `packages/lagrange_host/lib/lagrange_host/fleet.ex`, `authorized/2`: a loop host authorizes its forwarders' fleet keys with `git-shell` only, a check host with `restrict`; a target host's accounts hold no key the primary authorizes.
- `git branch -a` on 2026-12-06 in this clone: no `lghostpool` branch and no change "check-host loops land through the primary's train" on main, so task E of the brief has nothing to mark.

## Decisions

- **D1. The primary is one fleet key, `primary:`.** One source of truth beside the rows it orders. Without it the first loop row is the primary, so a fleet written before this change keeps its chain unless its first row is a check host. A check row cannot be primary: it holds no loops and authorizes `restrict` keys.
- **D2. The guard is a file the role writes and the hook reads.** The hook already runs on every mirror; a file in the mirror keeps one hook and lets the role remove it (remove over toggle). The file's absence means "take every push", which is what a mirror outside a fleet did before.
- **D3. The forwarder names itself in a push option.** Authentication stays the ssh key the fleet already authorizes; the option says which authorized client a push is, so a stale client remote, a local loop or the train on a target is refused. A local account that can write the repository's files is not stopped by any hook; the guard protects against a client that still points here, not against that account.
- **D4. The switch pushes from the old primary, not fetches on the new one.** The old primary already reaches the new one with its fleet key as its forward; the new one holds no key the old primary authorizes. The push carries `lagrange-forward=OLD`, which the new primary's guard admits while it is still a target. No refspec is forced, so git itself refuses a non-fast-forward head and a moved tag.
- **D5. Converge order: old primary, new primary, the rest.** Until the old primary converges it still forwards everything a client pushes there to the new one; once it does, it refuses clients. Until the new one converges, it refuses them too: a short window where no client push lands, never one where two land.
- **D6. Roles swap with the primary.** The owner's case moves 178 from check to loop and 130 from loop to check; the primary must be a loop row, so a check NAME becomes one and the old primary takes NAME's former role. Two loop rows keep their roles.
- **D7. No `pushInsteadOf` to the primary on a target.** It would need the target's accounts to hold a key the primary authorizes for pushes; a target runs checks only, so a refusal naming the primary costs less privilege.
- **D8. The target arms its own guard on its forwarder's first option (`deployment/FR-2047`).** Converging targets first refused every forward of an older primary, which sends no option (incident 2026-12-06 06:06Z, 178 and 130); converging the primary first fails its push to an older target, which advertises no push options. So the hook records each listed name a push carries in `lagrange-forward-armed` and refuses an optionless push only once a listed name is there; the forward retries without the option on `does not support push options`. Until the first option arrives the target takes every push, as it did before this change, and warns. Rejected: the fleet recording each primary's converged pin for the target to read (new shared state across host repositories, and the target must converge again after the primary, so order still matters); the primary's converge writing the target file over the fleet key (a loop target authorizes that key for `git-shell` only, and two writers of one file fight the target's own converge); identifying the forwarder by its ssh key through a `command=` in `authorized_keys` (changes every check host's access for workstations and routers too).

## Risks / Trade-offs

- [A forward to a target not yet converged with this change fails on the push option] -> the forward sends it again without the option (D8).
- [An unarmed target takes a client's push] -> as every mirror did before this change, with a warning naming the primary; the primary's first forward with the option arms it.
- [A fleet whose first row is a check host changes its chain head] -> such a fleet now heads at its first loop row; name `primary:` to keep another.
- [The local-play role tests cannot run on a converged host (`deployment/FR-304`)] -> the hook's behaviour is tested without Ansible; the play tests run where local plays may.

## Forward review

### Related changes

- `describe-the-host-fleet-in-one-file`: extended; the fleet file gains `primary:` and the chain its order.
- `forward-main-to-the-public-repository-by-fast-forward-only`: kept; a row's own forward carries no option, and both pushes of a fleet forward carry it.
- `forward-current-main-to-a-check-host`: kept; a check host is a forward target like any other.

### Options

Two-way door: removing `primary:` and the target files returns every mirror to taking every push; the role removes `lagrange-forward-armed` with them.

### Load and time budget

One option per forward push and two small file reads per received push on a target. The switch moves each shared product's refs once, over the existing forward link.

### Complexity

Derive: O(hosts x products) per host, as before.

### Resource bounds

None new: two small files per target mirror; `lagrange-forward-armed` holds at most one line per listed forwarder.

### Recursion and re-entry

A target that forwards on (a chain of three) sends its own name; each hop admits only its predecessor or a router. Running the switch twice refuses the second as "the primary already".

### Failure and degraded mode

A forward refused by the guard is logged in `forward.log` and retried on the next push. Hosts converge in any order: an unarmed target admits an older forwarder, and a newer forwarder falls back for an older target (D8). A failed switch transfer leaves the fleet and every host as they were. Between the two converges of a switch no client push lands; none is lost.

### Security and tenancy

The guard is not an authentication: the fleet's ssh keys stay that. It refuses a client that still points at a target. No key is added; the train's units leave the non-primary host.

### Public interface

Fleet key `primary:`; derived `name`, `primary`, `targets`; row key `forward_from`; `mix host.fleet primary NAME`; the mirror file `lagrange-forward-target` and the push option `lagrange-forward`. Compatible: a fleet without `primary:` keeps its loop-headed chain.

### Observability

A refused push names the primary's url to the pusher; a refused forward shows in the forwarder's `forward.log`; the switch prints one line per step.

### Second and third step

Pushing from a target host's accounts to the primary (`pushInsteadOf` and a key) if a target ever runs loops again; moving the train's queue state with the switch.
