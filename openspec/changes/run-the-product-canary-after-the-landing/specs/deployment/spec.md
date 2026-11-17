## ADDED Requirements

### Requirement: `deployment/FR-418` - a landing on the mirror's main starts the product canary on the host

A repository row marked `canary: true` SHALL get, on its mirror, a `post-receive` hook that, when a push moves `refs/heads/main`, writes the new sha to `lagrange-canary-request` in the mirror by a rename and returns at once, whatever else the hook does (a forward row keeps its forwarding, `deployment/FR-303`). The prepush account's `lagrange-canary.path` SHALL watch that file and start the oneshot `lagrange-canary.service`, which SHALL run `lagrange-canary MIRROR` once: it reads the newest sha in the request, runs `mix lagrange.canary --landed SHA --host` (`testing/FR-295`) in a worktree of that sha inside the heavy-run hold, and removes the request only if it still names that sha. A landing during a run SHALL cause one more run at the newest sha, and shas between SHALL be built by no run. A push to any other ref SHALL start nothing. A second converge SHALL change nothing.

#### Scenario: a landing starts one canary run {#deployment/FR-418/S1}
- **GIVEN** a converged host whose mirror row is marked `canary: true`
- **WHEN** a push moves the mirror's `main` to a new sha
- **THEN** `lagrange-canary-request` names that sha, the path unit starts `lagrange-canary.service` once, and the run builds that sha

#### Scenario: two landings during a run build only the newest {#deployment/FR-418/S2}
- **GIVEN** a canary run in progress at sha A
- **WHEN** `main` moves to B and then to C before it ends
- **THEN** the run at A ends, one run at C follows, and no run builds B

#### Scenario: another ref starts nothing {#deployment/FR-418/S3}
- **GIVEN** a converged host
- **WHEN** a push moves `refs/heads/lane/x` or a tag and not `main`
- **THEN** no request file is written and no unit starts

#### Scenario: a second converge changes nothing {#deployment/FR-418/S4}
- **GIVEN** a host converged once with a `canary: true` row that also has `forward:`
- **WHEN** it converges again
- **THEN** the converge reports no change, and a push still forwards to the row's URL and writes the request

### Requirement: `deployment/FR-419` - the canary result is a verdict row that names the product, the sha and the failed step, and Axonn is never built on the host

`lagrange-canary` SHALL end each run by appending one row of gate `canary` to the host verdict stream (`deployment/FR-359`) for the landed sha, with `repo=lagrange`, the run's log path, and `failed=PRODUCT:STEP,...` listing every failed step of every product. The host run builds the products the canary file does not declare blocking (`testing/FR-295`). The row SHALL be `warned` when a product failed or could not be fetched, and `ok` otherwise; it is never `red`, because no product the host builds blocks a push. A run killed before its end SHALL be `lost` at the next boot as any run is. The host run (`--host`) SHALL skip every product named in the host's never-built list, which holds `axonn` and no key or value of the canary file can empty, before it fetches, clones, mirrors or builds anything: no Axonn source, mirror or key SHALL exist on the host for the canary, and the log SHALL name the skipped product.

#### Scenario: a failing product is named in a warned row {#deployment/FR-419/S1}
- **GIVEN** a landed sha at which the non-blocking product `reelsberry` fails its `precommit` step
- **WHEN** the canary run ends
- **THEN** the stream holds a `canary` row for that sha with status `warned` and `failed=reelsberry:precommit`, and `lagrange-verdicts --follow` prints it

#### Scenario: healthy products give an ok row {#deployment/FR-419/S2}
- **GIVEN** a landed sha at which every non-skipped product passes
- **WHEN** the canary run ends
- **THEN** the row's status is `ok` and it holds no `failed` list

#### Scenario: a blocking product is not rebuilt on the host {#deployment/FR-419/S3}
- **GIVEN** a canary file naming the blocking product `example` and a landed sha
- **WHEN** the canary run ends
- **THEN** the log holds no line for `example`, the row has no `example` entry in `failed`, and the row is never `red`

#### Scenario: Axonn is skipped by name before any fetch {#deployment/FR-419/S4}
- **GIVEN** a canary file naming `axonn`, `reelsberry` and `example`, and a recording `git` on the path
- **WHEN** the host canary runs
- **THEN** the record holds no call that names Axonn's url, no directory for it exists under the run's canary directory, the log says `axonn: skipped on the host`, and a canary file that tries to set a key that re-enables it changes nothing

#### Scenario: a product that cannot be fetched is named {#deployment/FR-419/S5}
- **GIVEN** a landed sha and a non-blocking product whose url does not answer
- **WHEN** the canary run ends
- **THEN** the row is `warned` with `failed=reelsberry:fetch`
