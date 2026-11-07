## Context

See proposal.md for the measured churn. This section records how a key is
built today.

- `Gatehouse.Tests.Closure.build/2` reads `tests: [globals:]` from
  `.gatehouse.exs` and puts every matching file, plus the evaluated `tests:`
  section, in `graph.globals`. `closure_in/2` unions `graph.globals` with
  the files a test reaches, and `digest/2` hashes the sorted paths and file
  hashes into the key.
- `affected_in/3` treats a changed global as a cause that selects every test
  (`MapSet.member?(globals, cause) -> graph.tests`). A `mix.exs` or
  `test_helper.exs` is a local global: it selects only the tests of its own
  app directory.
- The repository has one lock, `mix.lock` at the root (133 rows). Packages
  point at it with `lockfile:` in their `mix.exs`, so a dependency version
  is shared by all of them. `examples/gatehouse_phoenix/mix.lock` is a
  separate lock that the packages do not use.
- The key of a tier test (`testing/FR-1041`) is the same closure key plus
  the tier's declared `inputs:`. `speed-up-the-dev-loop` keys a Molecule
  scenario over its own inputs (`testing/FR-1072`).

## Goals / Non-Goals

**Goals:**

- A one-row lock change reruns only the tests that can see that row.
- The narrowing is a superset of what a test can see, so a pass stays
  trustworthy. Where the scan cannot be sure, it keys over the whole lock.
- A person can see which globals cost the most reruns and decide.

**Non-Goals:**

- Anything in the proposal's Non-Goals.

## Decisions

### 1. A lock row is a name and its text

`Gatehouse.Tests.LockSlice.rows/1` reads `mix.lock` once per invocation as
Elixir terms (`Code.string_to_quoted` on the literal map, with no
evaluation) and returns `%{name => text}`, where `text` is the row's
quoted form re-printed with `Macro.to_string` and so independent of the
source layout. Row order and whitespace then cannot move a digest
(`testing/FR-1095/S4`). The lock rows already hold the version, the inner and
outer checksums, the source (hex, git with a ref, or path) and the list of
the row's own dependencies, so a changed row moves the text.

Considered: hashing the lines of the file between row keys. Rejected, since
the lock is written by Mix in a stable layout today but a hand edit or a
tool upgrade can change layout without changing a row.

### 2. The reached set is computed per package, then per test

`Gatehouse.Tests.LockSlice.package_deps/2` returns, for a package directory,
the dependency names its `mix.exs` declares and the packages it depends on
by path. The scan reads the `deps` function of the `mix.exs` AST and
collects the first element of every `{:name, ...}` tuple in a literal list,
including `path:` dependencies, with no regard to `only:` (a dev-only
dependency widens the slice, which is safe). It follows `path:` entries
to the other package's `mix.exs`, transitively, with a visited set.

A test's reached set is the union of `package_deps` for the test's own
package and for every package that owns a file in its closure, expanded
through the lock: for each reached name, add the names its row lists as its
dependencies, until nothing new appears (`testing/FR-1096/S1` to `S3`).
A test tagged `closure: :tree` reaches every package, so it takes the
union and gains nothing (`S5`).

Why "starts everything the package declares" and not "calls modules of the
dependency": `mix test` starts every runtime dependency of the package under
test, so a dependency can change a test's outcome without the test naming
one of its modules (a logger backend, a telemetry handler, a supervision
tree). Any narrower rule is a guess. This rule is a superset.

### 3. It fails wide

Any of these takes the whole lock for that test, with a reason that
`mix gatehouse.affected --explain` prints, so a person sees it and a later
change can remove it:

- a `mix.exs` whose `deps` is not a literal list (a call, a `++` with a
  function result, a module attribute);
- a declared dependency with no lock row (a typo, a path dependency in a
  lock that does not list it, a lock not yet updated);
- a `mix.exs` that does not parse.

The whole-lock key is the digest of all rows, not the file hash, so it
changes exactly when a row changes and is the same value across test files
in that state.

### 4. The scan is checked against Mix

A scan of an AST is a second implementation of what `mix deps` knows, and
it can drift when a `mix.exs` starts doing something new. A gate step
`lock_reach` runs `mix deps --all` in each package (a Mix command that lists
dependencies and fetches nothing) and compares the names with the scan.
It is keyed over every `mix.exs` and the lock, so it runs when those change
and only then. The Mix call is injected, so its logic is tested over
fixtures with no Mix (`testing/FR-1096/S6`).

### 5. Selection reads the diff of the lock

`mix gatehouse.affected` already takes the changed files. For `mix.lock`
it reads the base version of the lock (`git show <base>:mix.lock`), computes
the names whose row text differs, and selects the tests whose reached set
holds one of them (`testing/FR-1095/S5`). If the base cannot be read it
selects every test, as today. The printed cause is `mix.lock: <name>`.

### 6. A global declares who reads it, and proves it

`tests: [scopes:]` is a map from a `globals:` entry to a scope:

```elixir
scopes: %{
  "packages/*/priv/repo/migrations/**" => :reached,
  "ops/lib/lanes.ex" => ["ops/test/**", "packages/gatehouse/test/**"]
}
```

`:reached` means a file under `packages/X/` re-keys the tests that reach
package `X`, using the same reach as Decision 2. A glob list means the tests
matching it. No entry means every test, as today.

The proof of a scope is a row in `ops/baselines/globals_scope.tsv`:
`global`, `scope`, `fault` (a patch under `ops/baselines/globals_faults/`
that changes the global in a way a reader would notice), and
`failed_outside` (a count that must be zero). The replay applies the patch
to a scratch tree, runs every test file outside the scope with no keys, and
fails the row if any fails. That is a full-suite run per row, so the gate
only checks the row exists and is current (the patch applies cleanly and
the scope is the one in the row), and the full run on the server replays
the rows (`testing/FR-1097/S3`, `S4`). A scope never becomes active on a
branch before the first replay passes, since the row's `failed_outside` is
written by that replay.

Why a count and a fault, not a list of readers: a list of readers would be
a second statement of what the code does, and goes stale. A replayed
fault is a test of the claim itself, in the form this repository uses for
every hard rule (a Fault-injection and a Caught-by pair).

### 7. Which globals get a scope is a measurement

Task 1.1 runs `mix gatehouse.globals` and records, for each of the eight
globals, the commits in 30 days and the re-keyed tests. Only a global that
both changes often and re-keys many tests earns a scope. On the counts in
the proposal that is `mix.lock` first (handled by Decisions 1 to 5, which is
a better answer than a scope), then, if the counts hold, nothing else: three
commits touched `config/` and none touched a migration. The change then
ships the list and the machinery, and no scope, and says so.

### 8. Land in an order that proves itself

The lock slice goes first, behind a fallback that keeps the whole-lock key
(`GATEHOUSE_LOCK_SLICE=off`), is measured on real commits, and only then
becomes the default. Scopes follow in a later task, if any global earns one.

## Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.Tests.Closure.build/2`, `closure_in/2`, `digest/2` | adopted; the global entry is the only part replaced |
| `Gatehouse.Tests.Settings` `globals:` and `Glob.to_regex/1` | adopted; `scopes:` is a new key beside it |
| `Closure.affected_in/3` local-global branch (`mix.exs`) | adopted as the model for a scoped global |
| `Gatehouse.DepsAudit` lock parsing (`mix.lock` reads) | adopted if its parser returns terms without evaluating; else a second reader is not written and `LockSlice.rows/1` calls it |
| `Gatehouse.Tests.Store` keys and passes | adopted unchanged |
| Fault-injection and Caught-by pair (`docs/agents/testing-evidence.md`) | adopted as the proof form for a scope |
| `Gatehouse.Bookkeeping` keyed ceiling and `# change:` raise rule | adopted for `globals_scope.tsv`; a scope row that widens needs the tail |
| `block-the-next-landing-on-a-red-full-run` (`Ops.FullRun`) | adopted as the net and the replay runner; this change depends on it |
| `speed-up-the-dev-loop` `testing/FR-1072` scenario key | adopted; its lock input takes the slice through `LockSlice` |
| a hash of the lock's lines | not adopted, see Decision 1 |
| narrowing to the modules a test names | not adopted, see Decision 2 |

## Risks / Trade-offs

- **A reached dependency is missed.** The scan is a superset by rule and is
  checked against `mix deps` by a gate step. The full run catches the rest
  within one run, since it keys nothing.
- **A reach that is too wide saves nothing.** A test that reaches most of
  the lock reruns for most changes. Task 1.2 measures the share of tests
  re-keyed by each of the last 41 lock commits, with the whole-lock count
  beside it, before the default changes.
- **The lock changes in a way that moves no row but changes behavior.** The
  Elixir or OTP version lives in `mise.toml`, not in the lock, so it is
  outside this change; it is already a closure input only where a test reads
  it.
- **A scope hides a reader.** A scope needs a replayed fault with zero
  failures outside it. A fault that a reader would not notice proves
  nothing, so the row names the fault and a reviewer reads it.
- **A second reader of `mix.lock`.** Decision 1 reuses the deps-audit
  parser when it can.

## Enforcement

`testing/FR-1095` to `testing/FR-1097` are tested in
`packages/gatehouse/test/gatehouse/tests/` over fixture repositories with a
fake `mix deps` runner. The step `lock_reach` is a registered gate step, so
`mix gates.check` finds it and `mix precommit` runs it when a `mix.exs` or
the lock changes. The replay of `globals_scope.tsv` is part of the full run.
No test needs the network.

## Open Questions

None blocking. For the person: whether a global like `config/**` is worth a
scope is a measured choice in task 1.1, and the answer may be no.
