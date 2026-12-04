## Context

`Locks.seeds/3` diffs the base and current lock and maps each changed
entry to the tests of the apps that reach it (`reached/2`), or to the
files changed inside a readable git or path revision. `whole?/2` was
written before it and still counts every lock as global.

Reuse record: `Locks`' lock parsing and `reached/2`, `Base.changes/2`,
the step key's `whole` list. New: one public function in `Locks`.

## Decisions

### D1 `Locks.apps/3`: changed entries to app directories

`Locks.apps(root, lock, base)` answers `{:ok, %{dep => [app_dir]}}` for
the changed entries, or `:unreadable`. `since_paths/2` adds
`<app_dir>/mix.exs` for each, which every step scoped by paths already
treats as a change to that app. Alternative: add every file of each
app (rejected: a long path list for the same effect).

### D2 Step keys hash entries, not the lock

For a step whose matched files fall in known apps, the key holds the
sorted `name => entry` lines of the dependencies those apps reach. A
step with `paths: :tree` or files outside any app keeps the lock blob.
Alternative: drop the lock from keys (rejected: a bumped dependency must
rerun the steps that compile it).

### D3 Unreadable stays whole

A lock that fails to parse on either side, or a missing base, keeps
today's whole run, so a narrower run never hides a change.

### D4 Settings by section, through the schema owners

`Gatehouse.Config.sections_changed(root, base)` evaluates both sides of
`.gatehouse.exs` and returns the top-level keys whose values differ, or
`:unreadable`. `since_paths/2` maps each to the source file of the module
whose `schema/0` declares it (`gates/FR-036`) and adds that path, so the
existing path scoping and test closure do the rest. `tests:` and `gates:`
change selection and the step table themselves, so they stay whole, as
does a key no schema owns. Alternative: a hand-kept map from section to
steps (rejected: a second table that drifts from the readers).

### D5 Step keys hash owned sections, not the file

A keyed step's key holds `tests:`, `gates:` and the sections whose owner
modules its check reaches, in place of the file's blob. A step with
`paths: :tree` keeps the whole file.

## Risks

- A step that reads a dependency without its app naming it (a tool
  run from the root) is keyed by the whole lock under D2's tree rule.

- A step that reads a section through a module whose schema does not
  own it is missed until its owner declares it; the post-push full run
  finds it in one run.

## Open questions

None.
