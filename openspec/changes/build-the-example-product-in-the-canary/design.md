## Context

`Ops.Canary` clones each product of `ops/canary.exs` into
`tmp/canary/<product>`, fetches the declared ref, cleans the tree and
builds it with `LAGRANGE_PATH` set (`testing/FR-295`). A product that
cannot be fetched is skipped, a blocking one fails the step.
`.githooks/pre-push` does not start the after-push run yet, so the push
gate builds every product.

`examples/gatehouse_phoenix/mix.exs` takes `gatehouse` and
`gatehouse_openspec` from `GATEHOUSE_PATH/<name>` when that variable is
set, and from Hex `~> 0.1` when not. Its `mix.lock` holds no `gatehouse`
row, so it builds only against a checkout.

## Decisions

### D1. Copy the directory from `HEAD`, not the working tree

The push gate proves the commit being pushed, and the after-push run
builds a detached worktree at the pushed commit, so `HEAD` is the tree
under test in both. `git archive HEAD:<path>` writes it; `:erl_tar`
extracts it. Every entry but `deps` and `_build` is removed first, as
`git clean -fdq` leaves a clone's ignored build, so a warm run keeps
its compiled dependencies and a file the commit dropped is gone.

### D2. The copy is a repository of its own

`tmp/canary/` lies inside the Lagrange checkout. Without a `.git` of
its own the product's `git` calls reach Lagrange's repository: its
gatehouse would write its ledger into Lagrange's `.git`, and the
removed-package refusal's `git ls-files` would list nothing, so the
refusal would pass silently. The copy is committed with a fixed
identity, signing off and hooks off, so a host's global git
configuration cannot stop it.

### D3. `GATEHOUSE_PATH` for every product

The example's documented switch is `GATEHOUSE_PATH`. Setting it beside
`LAGRANGE_PATH` for every product costs nothing for a product that does
not read it, and keeps the example a plain gatehouse consumer.

### D4. The example is blocking

It cannot be skipped for a network or credential reason, so its
failure means the tree broke a consumer of `gatehouse`. Its warm cost
is small next to the other products, which build in parallel with it.

## Measurements

MEASURED 2026-11-09 on a developer Mac, the example built against this
checkout with `GATEHOUSE_PATH` set, by hand step by step:

| Step | Cold | Warm |
|---|---|---|
| `deps.get` (dev) | 8 s | 3 s |
| `deps.get` (test) | 2 s | 2 s |
| `compile --warnings-as-errors` | 54 s | 4 s |
| `precommit --all` | 62 s | 7 s |
| `test` | 5 s | 3 s |
| total | 131 s | 19 s |

Through `Ops.Canary.run/3` on the example alone, at ed590f41a: 121 s on a
new `tmp/canary/example`, then 17 s on the next run, each `ok example test`.

Cold is the first run on a host or after `tmp/canary/example` is
removed; it needs the Hex packages in the cache or hex.pm reachable.
A change to `packages/gatehouse` or `packages/gatehouse_openspec`
recompiles those two in the example on top of the warm figure.
