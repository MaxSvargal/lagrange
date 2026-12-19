## Context

The loop's settings are validated in three places that did not meet: `Gatehouse.Config.read/1` validates every
extension's section strictly, the watch reads them each tick through `Lagrange.Loop.Pin.settings/3`, and the mirror's
pre-receive hook judged only commit messages. A `--no-verify` push skips the local hooks, so only the mirror sees
every commit that reaches `main`.

## Decisions

- D1. One check, `Gatehouse.Config.check/1`: `read/1` with any exception turned into the file's path and its message.
  The step, the hook and the test of the reviewer case call it, so a refusal reads the same everywhere. Gatehouse
  names no product: the loop's rule reaches it as the `Lagrange.Loop.Config` extension the file lists.
- D2. The step declares `paths: [".gatehouse.exs"]`, so a diff that leaves the file alone skips it, and needs
  `compile`, so the extensions it validates with are loaded.
- D3. The hook runs `elixir` with `ERL_LIBS` set to the loop checkout's `_build/dev/lib`, the code the watch runs
  (`Lagrange.Loop.ServiceUnit` sets `MIX_ENV=dev`); it starts no `mix` and compiles nothing. It judges only
  `refs/heads/main` and only a changed blob, so other pushes cost one `rev-parse`.
- D4. A check that cannot run (no `elixir`, unreadable build, a missing module) admits the push with a warning: the
  user rule refuses only what harms, and the watch's alert still catches what passes.
- D5. The watch's alert is a second item beside `pin:<base>` with its own key, so it closes on its own when the
  settings load, and it names the commit. It reads no `on_wait:` from the refused file (that would evaluate a file
  the code refuses); the orchestrator's `Inbox.wait` wakes on any new orchestrator item.

## Risks / Trade-offs

- The hook's code is the checkout's build: a converge that has not rebuilt it judges with the older code, which is
  the code the watch runs too.
- A refusal at the mirror after the push reached another remote first would split them; the mirror is the git
  primary on 178, so nothing reaches another remote before it.

## Forward review

### Related changes

`read-newer-loop-settings-without-holding-the-watch` (`coding-loop/FR-1990`) lets the watch skip unknown top-level
keys; this change keeps the strict read in the gates, as that change says.

### Options

Two-way door: a `mix` task in the hook (rejected: a compile per push on a shared host); a refusal only in the watch (rejected: the
commit still lands and holds the loop).

### Load and time budget

The hook costs one `rev-parse` per pushed ref; a changed `.gatehouse.exs` on `main` adds one `elixir` start, about a
second. The step reads one file.

### Complexity

One function, one step, one shell function, two role tasks, two private functions in `Pin`.

### Resource bounds

One temporary directory per checked push, removed at once; no table grows: one item per repository.

### Recursion and re-entry

None: each tick opens or revises the one keyed item.

### Failure and degraded mode

D4: an unrunnable check admits with a warning; the watch keeps holding with its item open.

### Security and tenancy

The hook evaluates a pushed `.gatehouse.exs` as the pushing user, as every gate already does with the file; only
users who may push to the mirror reach it.

### Public interface

`Gatehouse.Config.check/1`, the step `settings`, the mirror file `lagrange-settings-check`.

### Observability

The refusal line `lagrange-settings: commit SHA (REF) ...`, the warning line, and the `settings-unreadable:<repo>`
item.

### Second and third step

The watch could restart on new code when the refusal comes from an older pin than the commit's.

### Grounding

`packages/gatehouse/lib/gatehouse/config.ex` (`read/1`, `check/1`), `packages/gatehouse/lib/gatehouse/steps.ex`
(`step(:settings)`), `packages/lagrange_loop/lib/lagrange/loop/pin.ex` (`settings/3`, `settled/1`),
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive`.
