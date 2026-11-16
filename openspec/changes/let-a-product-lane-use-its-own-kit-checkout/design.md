## Context

See proposal.md, Why. The state each decision starts from, read on
`server/main` at ef599b21:

- The root pin is written by hand in each product's `mix.exs`; no
  generator template writes it. `mix lagrange.upgrade`
  (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`) finds it with
  the regexes `@pin` and `@url`, fetches the new ref through a
  `GIT_CONFIG` `insteadOf` redirect to `LAGRANGE_PATH` (or
  `deps/lagrange`), and restores `mix.exs`, `mix.lock` and
  `deps/lagrange` on failure. It checks only that the ref is a commit of
  the local checkout (`commit?/1`, `fetchable?/1`), never of the URL.
- Upgraders run from `mix lagrange_kernel.upgrade`, keyed by the commit
  that introduced them (`{"cd5f4856", &Lagrange.Product.Upgrade.Layout.migrate/1}`).
  `Lagrange.Product.Wiring.findings/1` reports wiring a product must fix.
- `session-start.sh` replaces a linked `deps` with a copy (`cp -c -R`,
  then `cp --reflink=auto -R`, then `cp -R`) and leaves `_build` alone.
- No plugin script reads `LAGRANGE_PATH`; each inherits the session's
  environment, so every checkout of a session builds on one kit.
- `commit_dirs` in `gate-lib.sh` is one awk pass over the command: it
  applies each `-C` in order from the tool input's `cwd`, and knows
  nothing of `cd` or variables.

## Evidence

- The developer's report (2026-11-16, via the orchestrator): one change
  across Lagrange and Axonn, five causes ranked by time lost, as the
  proposal lists them.
- Read only, 2026-11-16: Axonn's agent worktrees under
  `.claude/worktrees/` hold `deps` as a symbolic link into the main
  checkout; Claude Code's `worktree.symlinkDirectories` setting makes
  such links.
- The per-repository `~/.claude/hook-env/<folder>.env` file is read by the
  third-party `elixir` plugin's pre-commit hook, not by Lagrange's
  plugin.

## Goals / Non-Goals

**Goals:**

- A product lane on a local kit checkout builds with no hand-set lock,
  link or environment.
- Every Lagrange tool that writes `deps` or `_build` writes the
  checkout's own.

**Non-Goals:**

- Changing Mix. The fix stays in the product's `mix.exs` and in Lagrange
  tools.
- A generator template for the root `mix.exs`. Products are not
  regenerated; they get the form through the upgrader.

## Decisions

### D1. The pin goes through one private function in the root `mix.exs`

```elixir
{:lagrange, lagrange_source(git: "https://...", ref: "abc123")}

defp lagrange_source(pin) do
  case System.get_env("LAGRANGE_PATH") do
    nil -> pin ++ [manager: :make, app: false, compile: false]
    path -> [path: path, manager: :make, app: false, compile: false]
  end
end
```

A path dependency is not a fetchable SCM, so Mix neither checks it
against `mix.lock` nor writes it there, and the lock's git entry stays as
the git pin wrote it. The URL and ref stay literal in the entry, so the
pin is still read by eye and by `@pin` and `@url`, whose `[^}]*?` already
crosses `lagrange_source(`. Alternatives: an `if` inside the deps list
(rejected: two literal entries to keep in step, and the pin command would
rewrite one); a module in `deps/lagrange` (rejected: the root `mix.exs`
cannot read a dependency before it is fetched).

### D2. A root-pin upgrader beside `Layout`, and a `Wiring` finding

`Lagrange.Product.Upgrade.RootPin.migrate/1` uses Sourceror, as `Layout`
does, to rewrite a literal `{:lagrange, git: URL, ref: REF, ...}` entry
of the root `mix.exs` into D1's form and to add `lagrange_source/1` once.
It is registered in `lagrange_kernel.upgrade` under the commit that lands
it, so `mix lagrange.upgrade` runs it on the first bump past that commit.
A literal entry it cannot rewrite (a pin built from a variable, say) is
left alone and reported. `Wiring.findings/1` gains a check naming a
literal root pin by file and line, so a product that skips the upgrade
still learns of it. Alternative: a regex rewrite in `lagrange.upgrade`
(rejected: `Layout` already owns AST rewrites of product sources with
idempotence tests).

### D3. The pushed-ref check reads the URL's tips

Before it writes anything, `mix lagrange.upgrade <ref>` resolves `<ref>`
to a commit C in the local checkout, as today, then runs `git ls-remote
--heads --tags URL` without the `insteadOf` redirect. C passes when it
is a listed tip or an ancestor of one (`git merge-base --is-ancestor C
TIP` in the local checkout, after fetching tips the checkout lacks by
sha into `FETCH_HEAD`). Otherwise it refuses naming the URL, C and `git
push <remote> <branch>`. An `ls-remote` that fails refuses with git's
stderr. Alternatives: `git branch -r --contains` in the local checkout
(rejected: trusts a remote-tracking ref that may be stale); a fetch of C
by sha from the URL (rejected: GitHub serves any reachable sha but not
every host does, and it fetches the whole history for one bit).

### D4. Links are replaced by copies before the first fetch

`mix lagrange.upgrade` and `session-start.sh` share one rule: for each of
`deps` and `_build` that is a symbolic link, resolve it, remove the link
and copy the target with `cp -c -R`, then `cp --reflink=auto -R`, then
`cp -R`; a dangling link is removed. `--dry-run` prints the replacement.
The shell rule stays in `session-start.sh` (extended to `_build`); the
Elixir side is one function in `lagrange.upgrade` calling the same `cp`
sequence. Alternative: refuse and ask the developer to unlink (rejected:
the link is made by a tool the developer may not control, and the copy
is what they would do by hand).

### D5. The kit file lives in the checkout's git directory

`$(git -C DIR rev-parse --git-dir)/lagrange-path` is per worktree
(`.git/worktrees/<name>/` for a linked one), never tracked, and survives
`git clean`. `gate-lib.sh` gains `kit_env DIR`, which prints
`LAGRANGE_PATH=<path>` when the file names a directory, and nothing
otherwise; every script prefixes its `mix` runs with it through `env`.
`session-start.sh` appends `export LAGRANGE_PATH=<path>` to
`CLAUDE_ENV_FILE`, next to `LAGRANGE_SESSION_ID`, and names a stale file
in its context. `mix gatehouse.lane.new --kit PATH` writes the file
after the worktree is created and refuses before creating anything when
`PATH` is not a directory. Alternatives: a tracked `.lagrange-path`
(rejected: a local path would be committed); `.envrc` (rejected: needs
direnv and is read by no hook); keying `~/.claude/hook-env/` by worktree
(rejected: that file belongs to another plugin).

### D6. `commit_dirs` follows `cd` and assignments, and refuses the rest

The awk pass keeps a current directory, starting at `cwd`, and a table of
assignments. Per simple command, split on `&&`, `||`, `;` and `|`: `cd
DIR` and `pushd DIR` move the current directory (relative to it);
`NAME=value` and `export NAME=value` record a value; a `git` with
subcommand `commit` applies its `-C` options from the current directory.
`$NAME` and `${NAME}` in a path expand from the table, then from `HOME`.
A path still holding `$`, `$(` or a backquote is printed as
`unresolved:<path>`; `precommit.sh` exits 2 with the path and `git -C
<absolute path> commit` as the form to use, and `background-gate.sh`
skips it. A `cd` inside a subshell `( ... )` is scoped to it.
Alternatives: run the command in a dry shell (rejected: executes user
code in a hook); expand from the hook's own environment (rejected: it is
not the environment the command runs in).

### D7. Order of the work

Item 5 (D6) and the kit file (D5) touch only the plugin and land first,
because they also stop a kit commit from a product session being graded
in the product. D4 next, then D1 to D3, which need a product fixture.

### D8. The install report names the elixir plugin's hook

`mix gatehouse.install` leaves an enabled `elixir@` plugin enabled and adds
one notice to its report: the plugin's own pre-commit hook runs on each git
commit beside the `gatehouse-openspec` gate, and the owner sets it to false
in `.claude/settings.json` if the two overlap. Alternatives: disable it
(rejected: a person's choice per product, and the plugin also carries
skills the product may use).

### D9. Fetching steps of the pin command run with `LAGRANGE_PATH` unset

`mix lagrange.upgrade` runs `deps.update`, `deps.get` and the restore with
`LAGRANGE_PATH` removed from the child environment, so `lagrange_source/1`
returns the git pin and `mix.lock` records the new ref; the redirect still
fetches from the checkout. Found while documenting D1: with the variable
set, as in a lane with a kit file, the bump moved `mix.exs` and left the
lock at the old ref. Alternatives: refuse the bump while the variable is
set (rejected: a lane with a kit file is the case this change serves).

## Reuse record

- `Gatehouse.OpenSpec.LaneNew.clone_in/2`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`):
  the lane's copy of `deps` and `_build`; reused as is, `--kit` is added
  beside it.
- `session-start.sh` link replacement: extended from `deps` to `_build`,
  and its `cp` sequence is the one D4 copies into `lagrange.upgrade`.
- `Gatehouse.Handback` clone and `Gatehouse.Maintain` symlink detection:
  read; they clone into throwaway worktrees and do not replace a link in
  place, so neither is called.
- `Ops.Lanes.prepare_deps/3` (`ops/lib/lanes.ex`): Lagrange's own lanes
  only, owned by `close-the-push-guard-and-worktree-gaps`; not reused.
- `Lagrange.Product.Upgrade.Layout` and its Sourceror helpers: D2 follows
  its pattern and shares its source reader.
- `Lagrange.Product.Wiring.findings/1`: extended with one check.
- `mix lagrange.upgrade` `redirect/1`, `commit?/1`, `fetchable?/1`:
  kept; D3 adds a check beside them.
- `gate-lib.sh` `commit_dirs`: extended in place.
- Considered: Mix's `:override`/`deps.unlock` around the pin (rejected:
  each run would rewrite `mix.lock`).

## Enforcement

Each requirement is graded by the tests the contract names: fixture
products and bare fixture remotes in `lagrange_gen` and
`lagrange_kernel`, and the plugin script tests in `gatehouse_openspec`
with a `mix` stub on the `PATH`. `mix precommit` runs the affected apps;
`mix prepush` runs all of them. The `Wiring` finding reaches a product
through its own `mix precommit`.

## Risks / Trade-offs

- [Mix may change how a path dependency treats the lock] → FR-271/S1
  asserts the lock bytes, so a Mix bump that breaks it fails the test.
- [`close-the-push-guard-and-worktree-gaps` also edits `session-start.sh`
  (D5, D7 there)] → whichever lands second merges in a throwaway worktree
  (`mix gatehouse.handback`) and runs both test files; the edits touch
  different blocks.
- [A shell parser in awk cannot be complete] → D6 refuses what it cannot
  read rather than guessing, and names the form that always works.
- [A product that keeps the `elixir` plugin's pre-commit hook still runs
  it] → out of reach; the proposal names `mix gatehouse.install` as the
  way to the fix.
- [`ls-remote` costs a network round trip per bump] → once per run, and
  only for a ref that is not already the pin.

## Migration Plan

Products move on their next `mix lagrange.upgrade` past this change: the
upgrader rewrites the pin, and the lock is unchanged. Rollback is the
pin's previous ref; a product that wants the literal pin back writes it,
and `Wiring` names it. A worktree that wants a local kit gets `--kit` at
creation or writes the file by hand.

## Open Questions

None. Disabling the elixir plugin's hook was decided as D8 (name it, do
not disable it). A `WorktreeCreate` hook that copies `deps` and `_build`
at creation is not added now; D4 covers every link whatever made it.
