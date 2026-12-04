## ADDED Requirements

### Requirement: `deployment/FR-1935` - the forward moves public main and green by fast-forward only

The mirror's `post-receive` hook of the `loop_host` role SHALL push
`refs/heads/main` and `refs/heads/green` to a row's forward URL without a
forced update, and SHALL keep the forced refspec for every other head and
for tags. When the remote refuses the update of `main` or `green` as a
non-fast-forward, the hook SHALL write the line
`REF<TAB>PUBLIC<TAB>refused: public moved<TAB>TIME` to `forward.state`,
write `forward-diverged` holding the public and the mirror commit, leave
the public ref as it was, and exit 0. The hook SHALL NOT pass `--force`,
`--force-with-lease` or a `+` refspec for `main` or `green`.

#### Scenario: a mirror main ahead of the public main fast-forwards it {#deployment/FR-1935/S1}
- **GIVEN** a rendered hook for a row whose forward URL is a bare repository at commit A, and a mirror whose `main` and `green` are at B, a descendant of A
- **WHEN** a push of `main` to the mirror runs the hook with `LAGRANGE_FORWARD_WAIT` set
- **THEN** the forward repository's `main` is B and `forward.state` holds `refs/heads/main`, B and `ok`

#### Scenario: a public main that moved is never overwritten {#deployment/FR-1935/S2}
- **GIVEN** the same row whose forward repository's `main` is C, a commit the mirror does not hold
- **WHEN** a push of `main` to the mirror runs the hook
- **THEN** the forward repository's `main` is still C, `forward.state` holds `refused: public moved` with C, `forward-diverged` names C and the mirror's `main`, and the hook exits 0

#### Scenario: no forced refspec names main or green {#deployment/FR-1935/S3}
- **GIVEN** the template rendered for a Lagrange row and for a RESHER row, each with a forward URL
- **WHEN** the rendered scripts are read
- **THEN** neither holds `--force`, `--force-with-lease`, `+refs/heads/main` or `+refs/heads/green`, and the forced head refspec excludes `refs/heads/main` and `refs/heads/green`

### Requirement: `deployment/FR-1936` - public commits come into the trunk through the mirror

At each watch tick, for each repository row with a forward URL, the watch
SHALL fetch the public `main` into `refs/public/main` of the loop's
checkout, read only. When that commit holds commits the mirror's `main`
lacks, the watch SHALL keep one inbox item keyed `public-ahead:REPO`,
addressed to the orchestrator, naming the public and the mirror commit,
their merge base and the count of commits only on each side, and SHALL
push `train/public-SHA12`, SHA12 the first twelve digits of the public
commit, to the mirror once per public commit. The item SHALL close at the
first tick whose mirror `main` holds the public commit. A failed fetch
SHALL record a `public_check` event with the reason and open no item.

#### Scenario: public commits open one item and one train branch {#deployment/FR-1936/S1}
- **GIVEN** a fixture mirror at B and a fixture public repository at C, with merge base A, two commits only on the public side and three only on the mirror side
- **WHEN** two watch ticks run
- **THEN** one item `public-ahead:fixture` names C, B, A, 2 and 3, and the mirror holds `train/public-` with C's first twelve digits, pushed once

#### Scenario: an item closes when the mirror holds the public commit {#deployment/FR-1936/S2}
- **GIVEN** the item of S1, then the mirror's `main` moved to a merge holding C
- **WHEN** the next tick runs
- **THEN** the item is closed and no new train branch is pushed

#### Scenario: a failed public fetch is recorded, not an item {#deployment/FR-1936/S3}
- **GIVEN** a row whose forward URL refuses the connection
- **WHEN** the tick runs
- **THEN** one `public_check` event names the row and the reason, and no item opens
