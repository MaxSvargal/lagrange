## Context

The store is a directory of empty files named by key
(`packages/gatehouse/lib/gatehouse/tests/store.ex:40-45`), with sibling directories named by suffix
(`Store.beside/2`, `packages/gatehouse/lib/gatehouse/tests/store.ex:34-38`). Its place is the git common directory
plus the setting (`packages/gatehouse/lib/gatehouse/tests/store.ex:14-18`), which every worktree of one clone shares
and no other clone sees. The check host runs eight lane-gate seats per
product, each its own clone, and the router chooses among them by expected
finish (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:23-36`).

## Goals / Non-Goals

Goal: a pass recorded by one seat excuses the same key on every seat of the
host that runs as the same user. Non-goal: affinity routing, cross-host
sharing.

## Decisions

### D1. Absolute or home-relative `store:` is the directory

`Store.default/2` returns `Path.expand(store)` when the setting starts with
`/` or `~`, and today's join otherwise. One `.gatehouse.exs` line then works
on the loop host (one user, one clone) and on the check host (one user,
eight clones), because `~` expands per user.

Rejected: an environment variable per host. It needs a host role to write it
for every seat, and a run started by hand would miss it. Rejected: routing a
rerun to the first seat (see proposal, Non-Goals).

### D2. Concurrent writers

A pass is `File.touch!/1` of a key file (`packages/gatehouse/lib/gatehouse/tests/store.ex:40-43`), idempotent
across processes. A duration sample is read, prepended and written
(`packages/gatehouse/lib/gatehouse/tests/store.ex:93-100`); two seats writing the same test's samples at once can
lose one sample. That costs a prediction sample, never a pass, and the next
run writes again. No lock is added.

### D3. Say where the store is

`mix gatehouse.durations --store` prints the resolved directory. A person who
sees a whole-suite rerun on a seat can check that the seat reads the shared
store.

## Evidence

- `packages/gatehouse/lib/gatehouse/tests/store.ex:14-18`: the common
  directory is always the prefix.
- `elixir -e 'IO.puts Path.join("/a/.git", "/srv/x")'` prints `/a/.git/srv/x`
  (run on 130.17.17.61, 2026-11-23): an absolute setting today is silently
  nested under the git directory.
- `packages/gatehouse/lib/gatehouse/tests/settings.ex:67,148`: the setting
  is a plain string, default `"gatehouse-test-passes"`.
- `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:22-35`: the seat
  choice has no tree input.
- RESHER `220-rerun-only-unpassed-test-files-on-the-same-tree`, design.md D4:
  MEASURED 2026-11-23 `ls -ld ~/lane-gate/resher*/.git` on the check host,
  eight separate clones, and only `gatehouse-test-durations` in each git
  directory.

## Risks / Trade-offs

- A store shared by clones of different products would mix keys; keys are
  content hashes, so a foreign key never matches, and the name carries the
  product.
- Pruning (`mix gatehouse.affected --prune`) from one seat prunes for all
  seats, which is the intent.
