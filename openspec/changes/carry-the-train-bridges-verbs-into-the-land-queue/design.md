## Context

`mix gatehouse.land` has three verbs on main, `enqueue`, `run` and
`status` (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.land.ex:8`
to line 10), over `Gatehouse.OpenSpec.Land`. The approved
`keep-one-train-in-flight` adds the flight record, `express` and the
train's approvals and rehearsal set, all reading the entries the queue
holds. The bridge on the loop host holds the same notions in files.

## Evidence

MEASURED 2026-11-26 on 130.17.17.61 as dev1, read only with `sudo -n -u
dev2`:

- `wc -l /home/dev2/orch/trainq.sh /home/dev2/orch/lgtrain.sh`: 1058 and
  129, 1187 in all; sha256 prefixes `7e33516d64b5` and `da6d99b5aad9`
  (`bridge@HASH` form of `keep-one-train-in-flight`'s design).
- Ten hand copies beside it: `ls /home/dev2/orch | grep -cE
  '^trainq\.sh\.(bak|prev|pre)'` prints 10, among them
  `trainq.sh.prev-cheapapprove`.
- Its verbs (the `case` of `trainq.sh`, lines 954 to 1043 of that
  version): `add`, `priority`, `intake`, `status`, `express`,
  `cheapcheck`, `rehsetcheck`, `rehsetlocal`, `seedbuild`, `warmsave`,
  `tick`. `add` takes `--approve`, `--rehearse`, `--note`, `--repo` and
  `--priority` (its usage line 10); `--rehearse` is refused for RESHER
  (line 887).
- An entry is a shell file, for example
  `queue/20261125T191103-lane_roadmeta-lg-1125.entry` holding `REPO`,
  `BRANCH`, `APPROVE`, `REHEARSE` and `NOTE` lines; held entries sit in
  `held/<reason>/` (`conflict`, `owner-edit` among them).
- A supersede is a move plus a log line: `events.log` holds 80 lines
  naming `SUPERSEDE`, for example `SUPERSEDED train32-1125 entries ->
  held/superseded/train32-1125`.
- 19 entries in `queue/` at 14:20Z.

## Decisions

### D1 Options live on the entry

An entry gains `approve`, `rehearse`, `note` and `priority` fields in the
queue file under the common git directory. The train of
`coding-loop/FR-852` reads `approve` and the set of `coding-loop/FR-870`
reads `rehearse` as extra names. Alternative: a side file per option.
Rejected: one entry, one record, as `enqueue` already updates an entry in
place.

### D2 Supersede keeps the place

`supersede OLD NEW` swaps the branch and head of OLD's entry for NEW's,
keeps its position and options (an option given on the command replaces
the old one), and writes `superseded OLD by NEW: REASON` to the land log.
An OLD that is in the flying train is refused, naming the train: the
train's own requeue of `coding-loop/FR-850` handles it after the flight.

### D3 Import reads the bridge, never writes it

`import --bridge DIR` parses each `.entry` file as `KEY=VALUE` lines with
shell quoting removed (no shell runs it), enqueues in file name order,
and records `imported_from: DIR/FILE` on the entry, so a second run skips
it. Held entries are listed with their directory as the reason and are
not queued. The bridge's files are not moved or edited; the orchestrator
pauses the bridge.

## Risks / Trade-offs

- While both queues run, a branch could be in both: `import` refuses an
  entry whose branch is already queued and names it; the orchestrator
  pauses the bridge first (`keep-one-train-in-flight` task 4.2).
