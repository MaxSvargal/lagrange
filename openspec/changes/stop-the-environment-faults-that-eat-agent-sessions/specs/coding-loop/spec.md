## ADDED Requirements

### Requirement: `coding-loop/FR-10457` - a turn as a pool account owns Phoenix's template target

Before the agent CLI starts as a pool account, the as-user script SHALL replace `deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex` of the worktree, when another account owns it, with this account's copy, contents, mode and times kept, through the group-writable directory, and SHALL name on standard error a file it could not replace. A file this account owns, or no file, SHALL stay as it is.

#### Scenario: another account's template target becomes the turn's own {#coding-loop/FR-10457/S1}
- **GIVEN** a worktree whose Phoenix template target another account owns
- **WHEN** a turn as a pool account starts there
- **THEN** the target is a new file of the turn's account with the same contents, no temporary file is left beside it, and a target the account already owns keeps its inode

### Requirement: `coding-loop/FR-10458` - a focused run with no container engine goes to a seat

When `mix lagrange.focus` would run its files on this host, `lagrange-lane-run` is on `PATH` and `docker info` does not succeed within 10 seconds, it SHALL run `lagrange-lane-run REPO files:PATH,... --wait 1800` in the checkout, REPO the base name of the `origin` remote without `.git`, print one line `route: no docker here; ` followed by that command, stream its output and end with its exit status. Otherwise it SHALL run `mix test` here as before. Through the alias `Lagrange.Loop.MixAlias` gives a project, `mix lagrange.focus` SHALL load the build in place with no dependency check and no compile, and compile the dependencies first only when the task is not built, so a turn as a pool account in a slot another account built reaches the route.

#### Scenario: no docker sends the files to lagrange-lane-run {#coding-loop/FR-10458/S1}
- **GIVEN** a checkout with origin `/srv/git/lagrange.git`, a `docker` that fails and a `lagrange-lane-run` on `PATH`
- **WHEN** `mix lagrange.focus` runs two test files on a local route
- **THEN** `lagrange-lane-run lagrange files:A,B --wait 1800` runs in the checkout, the line naming it is printed and the run ends with its exit status

#### Scenario: a focused run on a built checkout compiles nothing {#coding-loop/FR-10458/S2}
- **GIVEN** a project whose build holds the `lagrange.focus` task, and a dependency source changed since
- **WHEN** `mix lagrange.focus PATH` runs
- **THEN** the task runs, no file of the build changes and no `Compiling` line is written

### Requirement: `coding-loop/FR-10459` - a switched slot invokes the platform's skills by name

`Slot.switch/4` SHALL link each skill directory of the first of `packages/gatehouse_openspec`, `deps/gatehouse_openspec` and `deps/lagrange/packages/gatehouse_openspec` holding `priv/claude_plugin/skills/` into the slot's `.claude/skills/<name>` where the slot has no entry of that name, and SHALL list each link as `/.claude/skills/<name>` in the repository's `info/exclude`, so the slot stays clean and no commit takes it.

#### Scenario: the platform's skill resolves by name and the slot is clean {#coding-loop/FR-10459/S1}
- **GIVEN** a repository tracking the platform's `lagrange-lane-protocol` skill and a product skill under `.claude/skills/own`
- **WHEN** a slot is switched to it, and switched again
- **THEN** `lagrange-lane-protocol` and `own` both resolve by bare name each time and `git status --porcelain` is empty
