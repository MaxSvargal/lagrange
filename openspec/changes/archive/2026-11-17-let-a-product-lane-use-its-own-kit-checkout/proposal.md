## Why

A product developer landed one change that touched both Lagrange and
their product (Axonn), and most of the time it took went to how the
product reaches its Lagrange checkout, not to the change. They reported
five causes, ranked by the time each cost (design.md, Evidence):

1. **The root pin ignores `LAGRANGE_PATH`.** A product's root `mix.exs`
   declares `{:lagrange, git: ..., ref: ...}`. Every `lagrange/1` path
   dependency already follows `LAGRANGE_PATH`, but Mix still checks
   `deps/lagrange` against `mix.lock` for the git pin. A product built
   on a local kit checkout therefore fails with a lock mismatch, needs a
   `deps/lagrange` at the pinned commit, and needs the hook environment
   to be set up by hand.
2. **A worktree can write through a link to the main checkout.** Agent
   worktrees of the product had `deps` as a symlink into the main
   checkout. Lagrange's session hook replaces a linked `deps` with a copy
   (`testing/FR-1003`), but it does not replace a linked `_build`, and
   `mix lagrange.upgrade` fetches into whatever `deps` resolves to. So a
   pin bump in such a worktree moves the main checkout's deps.
3. **One `LAGRANGE_PATH` serves every worktree.** The only per-checkout
   setting the developer found was one file per repository under
   `~/.claude/hook-env/`, so each worktree that needs another kit
   checkout needs the file changed first.
4. **A pin can name a commit nobody else can fetch.** `mix
   lagrange.upgrade <ref>` fetches the ref from the local checkout
   (`platform/FR-075`), so the product's lock can name a commit that is
   on no branch of the pin's `git:` URL. Every other clone and the CI
   then fail, long after the bump.
5. **The commit hook graded the wrong repository.** For a Lagrange commit
   made from a product session, the product's gate ran unless the command
   was `git -C <literal path> commit`. Lagrange's own hook reads `-C`
   options and the session's `cwd` only (`verification/FR-1050`), so a
   `cd <kit> && git commit` or a `git -C "$W" commit` is graded in the
   session's checkout.

## What Changes

- **The root pin follows `LAGRANGE_PATH` (`platform/FR-271`).** The
  root `mix.exs` takes the pin through one private function,
  `lagrange_source/1`, which returns `path: LAGRANGE_PATH` when the
  variable is set and the `git:` pin otherwise. With it set, `mix
  deps.get` leaves `mix.lock` unchanged and nothing reads `deps/lagrange`.
  `lagrange_kernel.upgrade`, run by `mix lagrange.upgrade`, rewrites a
  product's literal pin into this form, and the README shows it.
- **A pin bump refuses an unpushed ref and never writes through a link
  (`platform/FR-272`).** `mix lagrange.upgrade <ref>` refuses, before
  it writes anything, a ref that no branch or tag of the pin's `git:`
  URL holds, naming the URL and the push to make. Before it fetches, a
  `deps` or `_build` that is a symlink is replaced by a copy of what it
  points to, so the bump reaches no other checkout.
- **The session hook replaces a linked `_build` too
  (`testing/FR-1307`).** It already replaces a linked `deps` with a
  copy; it does the same for `_build`.
- **A checkout names its own kit checkout (`verification/FR-1300`).** A
  file `lagrange-path` in the checkout's own git directory (per worktree,
  never tracked) names the kit checkout. The plugin's hooks read the file
  of the checkout they act on before the inherited `LAGRANGE_PATH`, the
  session hook exports it to the session, and `mix gatehouse.lane.new
  --kit PATH` writes it.
- **The commit hook follows `cd` and variables (`verification/FR-1050`,
  MODIFIED).** A `cd DIR` earlier in the same command moves the directory
  a later `git commit` commits in, and a `-C` or `cd` path that names a
  variable assigned earlier in the command is expanded. A commit whose
  directory still holds an unexpanded `$`, `$(` or backquote is refused,
  naming `git -C <absolute path> commit` as the form to use.

## Non-Goals

- Stable release tags, the tag-only pin rule and moving a product to a
  tag: `pin-products-to-a-stable-release-tag` owns them. This change
  adds only the pushed-ref check to the existing pin command; SCR-001 in
  that change asks it to build its move on `mix lagrange.upgrade` rather
  than a second pin command.
- Loop worktrees and prepush checkouts on a loop host:
  `start-loop-worktrees-from-a-warm-build` owns them.
- Lagrange's own lane preparation (`testing/FR-1068`, `FR-1069`) and the
  session hook's process group (`testing/FR-1067`):
  `close-the-push-guard-and-worktree-gaps` owns them.
- `mix gatehouse.lane.new` already clones `deps` and `_build` and never
  links them (`testing/FR-1109`); it gains only `--kit`.
- The third-party `elixir` plugin's pre-commit hook, which reads
  `~/.claude/hook-env/`. Lagrange cannot change it; a product gets items
  3 and 5 by enabling the `gatehouse-openspec` plugin (`mix
  gatehouse.install`).
- Sharing `deps` or `_build` between checkouts. Every fix here copies.
- Choosing who creates an agent worktree's links. Claude Code's
  `worktree.symlinkDirectories` setting makes them; this change makes
  Lagrange's tools safe whatever made them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: ADDED `platform/FR-271` and `platform/FR-272`.
- `testing`: ADDED `testing/FR-1307`.
- `verification`: ADDED `verification/FR-1300`; MODIFIED
  `verification/FR-1050`.

## Impact

- `packages/lagrange_kernel`, the app `lagrange_kernel`: a root-pin
  rewrite beside `Lagrange.Product.Upgrade.Layout`, run by
  `mix lagrange_kernel.upgrade`; `Lagrange.Product.Wiring` names a
  literal root pin.
- `packages/lagrange_gen`, the app `lagrange_gen`: `mix lagrange.upgrade`
  (the pushed-ref check, the link replacement, the pin regexes reading
  the new form).
- `packages/gatehouse_openspec`, the app `gatehouse_openspec`: the
  plugin scripts `gate-lib.sh` and each script that runs `mix`
  (`precommit.sh`, `background-gate.sh`, `gate-worker.sh`,
  `scoped-tests.sh`, `format-on-edit.sh`, `protected-paths.sh`,
  `orchestrator-handoff.sh`, `session-start.sh`);
  `Gatehouse.OpenSpec.LaneNew` and `mix gatehouse.lane.new` (`--kit`).
- `README.md`: the root pin form and the kit file.
- No resource, attribute or migration.

## Consumers

- Axonn: `mix.exs` (the root pin at its `{:lagrange, git: ...}` entry,
  beside the `LAGRANGE_PATH` path dependencies it already reads).
  Cost: one private function in the root `mix.exs`, written by `mix
  lagrange.upgrade`; a file per worktree for a local kit checkout.
  Escape hatch: a product keeps a literal pin; `Wiring` names it, and the
  product builds against `deps/lagrange` as today.
- RESHER: `mix.exs`, the same pin and `lagrange/1`.

## Metric

- Product lanes that build on a local kit checkout and hit a `lagrange`
  lock mismatch: every one on the developer's report. Target 0.
- Product locks naming a Lagrange commit that the pin's URL lacks, found
  after the bump: target 0.
- Kit commits from a product session graded with the product's gate:
  target 0.
