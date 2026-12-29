## ADDED Requirements

### Requirement: `testing/FR-2057` - every gate tree copy goes through one clone that keeps mtimes

`packages/gatehouse/priv/bin/gatehouse-clone-tree FROM TO` SHALL copy the directory FROM to TO whole or not at all:
into a partial directory beside TO, renamed to TO only when the copy succeeded, and removed otherwise. Every copied
file SHALL keep its mtime. It SHALL try `cp -c -p -R` on macOS, `cp --reflink=auto -p -R` on Linux, and `cp -p -R`
when the first fails or on any other system. When TO is named `_build` and FROM's parent holds `mix.lock`, it SHALL
write `TO/.gatehouse-clone` with FROM, the time and the SHA-256 of that `mix.lock`. `Gatehouse.Tree.clone/2` SHALL run
the script and return `:ok` or `{:error, output}`. The copies of `deps` and `_build` in `ops/scripts/prepare_deps.exs`,
`Gatehouse.CommitGate`, `Gatehouse.Handback`, `Gatehouse.Tests.Repeat`, `Gatehouse.Worktrees.Add`,
`Gatehouse.OpenSpec.LaneNew`, `Lagrange.Loop.TaskGate`, `mix lagrange.upgrade`, `gate-worker.sh` and `session-start.sh`
SHALL use it.

#### Scenario: a clone keeps mtimes and stamps the build {#testing/FR-2057/S1}
- **GIVEN** a checkout with `mix.lock` and a `_build` file whose mtime is a day old
- **WHEN** `Gatehouse.Tree.clone/2` copies `_build` into another directory
- **THEN** the copied file has the same mtime, and `.gatehouse-clone` names the source and the SHA-256 of `mix.lock`

#### Scenario: a cp without copy-on-write still keeps mtimes {#testing/FR-2057/S2}
- **GIVEN** a `cp` on the path that refuses `-c` and `--reflink`
- **WHEN** the script clones a directory
- **THEN** it copies with `cp -p -R` and every mtime is kept

#### Scenario: a failed copy leaves nothing {#testing/FR-2057/S3}
- **GIVEN** a `cp` on the path that writes one file and then fails
- **WHEN** the script clones a directory
- **THEN** it exits non-zero, TO does not exist and no partial directory is left

### Requirement: `testing/FR-2058` - a new recursive copy of `deps` or `_build` names the clone instead

`source_rules` SHALL report a finding for each recursive `cp` (`-R` or `-r`, in a shell file or a `System.cmd`
argument list) and each `File.cp_r` whose source or target names `deps` or `_build`, in every file it checks except
`packages/gatehouse/priv/bin/gatehouse-clone-tree`. The finding SHALL name `Gatehouse.Tree.clone/2` and the script.

#### Scenario: an Elixir copy of `_build` is refused {#testing/FR-2058/S1}
- **GIVEN** a module calling `System.cmd("cp", ["-p", "-R", Path.join(root, "_build"), to])`
- **WHEN** `source_rules` runs
- **THEN** it reports the line and names `Gatehouse.Tree.clone/2`

#### Scenario: a shell copy of `deps` is refused and the clone script is not {#testing/FR-2058/S2}
- **GIVEN** a shell script with `cp -R "$dir/deps" "$shadow/deps"`, and the clone script itself
- **WHEN** `source_rules` runs
- **THEN** it reports the shell script's line and nothing in the clone script

#### Scenario: another recursive copy passes {#testing/FR-2058/S3}
- **GIVEN** a module calling `File.cp_r(fixtures, tmp)`
- **WHEN** `source_rules` runs
- **THEN** it reports nothing for that line
