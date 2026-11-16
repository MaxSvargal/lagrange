## MODIFIED Requirements

### Requirement: `deployment/FR-253` - a clean loop checkout follows its mirror and a failed setup is recorded

For each repository an account's row names, when the account's checkout exists and its `origin` is
the mirror, the play SHALL fetch the mirror as the account and, when `git status --porcelain
--untracked-files=no` prints nothing, check out the mirror's row `branch` detached (`git checkout
--detach origin/<branch>`) as the account before it reads the setup state. The play SHALL NOT
create, merge, fast-forward, switch to or reset a local branch, SHALL leave every local branch as it
is, and SHALL NOT clean a checkout. A checkout with a changed tracked file SHALL stay where it is,
and the play SHALL print a `warning:` naming the account, the checkout and the dirty worktree.
Under check mode the play SHALL NOT fetch or check out. A `mix lagrange.loop setup`
that exits non-zero SHALL NOT fail the play: the play SHALL print a `warning:` naming the account,
the repository and the last lines of its error, SHALL write no stamp, and SHALL go on with every
other account and repository, so the next converge runs the setup again. `mix host.probe --loop`
SHALL report a clone whose setup stamp is missing, or differs from the digests of the clone's
`mix.lock` and host profile, as a `warn` row.

#### Scenario: a clean checkout behind the mirror fast-forwards {#deployment/FR-253/S1}
- **GIVEN** `dev1`'s clean checkout at the mirror's `green` of yesterday, one commit behind
- **WHEN** the loop play converges
- **THEN** the checkout's `HEAD` is detached at the mirror's `green`, the play prints no `warning:`, and a second converge changes nothing

#### Scenario: any other checkout stays and is named {#deployment/FR-253/S2}
- **GIVEN** a checkout behind the mirror with a modified tracked file
- **WHEN** the loop play converges
- **THEN** its `HEAD`, branch and files are unchanged and the play prints a `warning:` naming `dev1`, the checkout and the dirty worktree

#### Scenario: check mode moves nothing {#deployment/FR-253/S3}
- **GIVEN** `dev1`'s clean checkout behind the mirror
- **WHEN** the loop play runs with `--check`
- **THEN** the checkout's `HEAD` and its remote-tracking refs are unchanged

#### Scenario: a failed setup is recorded and rerun {#deployment/FR-253/S4}
- **GIVEN** `dev1`'s `mix lagrange.loop setup` exits 1 printing an error
- **WHEN** the loop play converges, and then converges again with a working setup
- **THEN** the first converge exits 0 with a `warning:` naming `dev1`, the repository and the error and leaves no stamp, and the second runs the setup again and writes the stamp

#### Scenario: the probe names a stale setup {#deployment/FR-253/S5}
- **GIVEN** a clone with no stamp, and another whose stamp differs from the digests of its `mix.lock` and host profile
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints a `warn` row for each clone, and an `ok` row once the stamp equals the digests

#### Scenario: a clean checkout on another branch is switched to the row's branch {#deployment/FR-253/S6}
- **GIVEN** `dev1`'s checkout on a local `topic` with one commit the mirror lacks, and on a local `green` ahead of the mirror's
- **WHEN** the loop play converges, and then converges again
- **THEN** the checkout's `HEAD` is detached at the mirror's `green`, each local branch still names its commit, the play prints no `warning:`, and the second converge changes nothing

#### Scenario: check mode does not switch {#deployment/FR-253/S7}
- **GIVEN** `dev1`'s clean checkout on `topic`, behind the mirror's `green`
- **WHEN** the loop play runs with `--check`
- **THEN** the checkout's branch and `HEAD` are unchanged

#### Scenario: a diverged checkout whose commits the mirror holds by patch moves onto the mirror's branch {#deployment/FR-253/S8}
- **GIVEN** `dev1`'s clean checkout on a local `green` with one local commit, and a mirror whose `green` holds the same change as a different commit plus one more
- **WHEN** the loop play converges, and again with a local commit the mirror lacks by patch
- **THEN** both times the checkout's `HEAD` is detached at the mirror's `green`, the local commit stays on the local branch, the play prints no `warning:`, and the setup runs once per move

### Requirement: `deployment/FR-258` - the loop host proves main whole each night and moves green forward on a pass

For the repository marked `prepush: true`, the loop_host play SHALL install `/usr/local/bin/lagrange-green`, and SHALL install no mirror hook that starts a proof. A landed `main` moves `green` with it in the same push (`coding-loop/FR-249`, `coding-loop/FR-032`). `lagrange-green <mirror> <lagrange-prepush>` SHALL take the mirror lock, read the tip of `main`, exit 0 without proving when `lagrange-green-full` already names that tip, and otherwise run `lagrange-prepush main <sha> --nightly` and wait for it. On a pass it SHALL set `refs/heads/green` to the sha when `green` is absent or an ancestor of the sha, and remove `lagrange-green-failed` from the mirror. On a failure, a refused start, or a `green` that is not an ancestor, it SHALL leave `green` and write `<sha><TAB><log path or reason>` to `lagrange-green-failed`. A loop's checkout of the repository follows the branch its row names; the loops of Lagrange name `green`. A repository not marked `prepush: true` SHALL get no helper.

#### Scenario: the converge installs the helper and no proof hook {#deployment/FR-258/S1}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in
- **WHEN** the loop play converges, and then converges again
- **THEN** `lagrange-green` exists, the mirror holds no hook that writes a request or starts a proof, the second converge reports no change, and a repository not marked gets no helper

#### Scenario: a proof passes and green follows {#deployment/FR-258/S2}
- **GIVEN** a mirror whose `main` is one commit ahead of `green`
- **WHEN** `lagrange-green` runs and the prepush passes
- **THEN** `green` moves to the tip and no marker exists

#### Scenario: a failed proof leaves green and names the log {#deployment/FR-258/S3}
- **GIVEN** `mix prepush` fails
- **WHEN** `lagrange-green` runs
- **THEN** `green` is unchanged and `lagrange-green-failed` holds the sha and the run's log path; a later pass removes the marker

#### Scenario: green moves forward only {#deployment/FR-258/S4}
- **GIVEN** `green` is an ancestor of the tip, or is not
- **WHEN** the proof passes
- **THEN** `green` moves to the sha in the first case, and in the second stays and the marker says it is not an ancestor

#### Scenario: a push of main starts no proof {#deployment/FR-258/S5}
- **GIVEN** the converged mirror
- **WHEN** `main` and `green` are pushed together to one sha, and separately `main` alone
- **THEN** no proof process starts and no marker is written either time

### Requirement: `deployment/FR-295` - main is proved whole each night with every tier

`lagrange-prepush BRANCH SHA SINCE` SHALL run `mix prepush --since SINCE` in
the seat's clone, and without SINCE `mix prepush` as before.
`lagrange-prepush BRANCH SHA --nightly` SHALL run `mix prepush` and then
`mix test.tiers` with the `integration_docker` and `local_play` tiers (the
`local_play` tier only where the host carries no converged marker,
`deployment/FR-304`) and the container variant of the topology suite (`testing/FR-1189`) turned
on, and SHALL pass only when both pass. Each run of `lagrange-green`
(`deployment/FR-258`) SHALL write `<sha><TAB>passed` or `<sha><TAB>failed
<log path>` to `lagrange-green-full` in the mirror; a failed one SHALL also
write `lagrange-green-failed` and leave `green`. The loop_host play SHALL
install for the prepush account a `systemd --user`
`lagrange-green-full.timer`, enabled, on `lagrange_loop_green_full_schedule`
(default `*-*-* 03:00:00`, `Persistent=true`), whose oneshot service runs
`lagrange-green`. A failed night SHALL hold no landing and no loop start;
it shows as the red main of `coding-loop/FR-238`. A second converge SHALL
change nothing.

#### Scenario: lagrange-prepush runs since a ref {#deployment/FR-295/S1}
- **WHEN** `lagrange-prepush develop <sha> <since>` runs
- **THEN** it runs `mix prepush --since <since>` in the seat's clone

#### Scenario: the night proves the tip whole with its tiers {#deployment/FR-295/S2}
- **GIVEN** a mirror whose `green` is the tip of `main`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip> --nightly`, which runs `mix prepush` and then `mix test.tiers` with both tiers on, writes `<tip><TAB>passed` to `lagrange-green-full`, and leaves `green` at the tip

#### Scenario: the timer runs the proof once per tip {#deployment/FR-295/S3}
- **GIVEN** a converged loop host
- **WHEN** `lagrange-green-full.service` runs twice on one tip
- **THEN** the first run proves the tip and the second proves nothing; the converge writes and enables the timer, and a second converge changes nothing

#### Scenario: a failed night marks main red and holds nothing {#deployment/FR-295/S4}
- **GIVEN** a mirror whose `green` is the tip, and a tier that fails
- **WHEN** `lagrange-green` runs, and a landing then pushes `main` and `green` together
- **THEN** the run writes `<tip><TAB>failed <log>` to `lagrange-green-full` and the log to `lagrange-green-failed`, leaves `green` and exits 1, and the landing's push is accepted

### Requirement: `deployment/FR-284` - a converge that moves a loop's code restarts its running unit

For a repository row with `watch`, when the account's unit file exists
and the unit is active, and the converge moved the checkout's `HEAD` or
ran `mix lagrange.loop setup` with status 0, the play SHALL run
`systemctl --user daemon-reload` and `systemctl --user restart` of the
unit as the account. The restart SHALL end no running loop: loops run in
their own units (`coding-loop/FR-262`) and finish on the code they
started with. The play SHALL NOT restart a unit when neither happened,
SHALL NOT restart a unit that was not active (the enable step starts it),
and under check mode SHALL run neither. A restart that fails SHALL NOT
fail the play: the play SHALL print a `warning:` naming the account and
the unit.

#### Scenario: a moved checkout restarts the running unit {#deployment/FR-284/S1}
- **GIVEN** `dev1`'s unit is enabled and active and the mirror's `green` is one commit ahead of the checkout
- **WHEN** the loop play converges, and then converges again
- **THEN** the unit is restarted once, after a `daemon-reload`, the checkout's `HEAD` is a commit `green` names, and the second converge restarts nothing

#### Scenario: a setup that ran restarts the running unit {#deployment/FR-284/S2}
- **GIVEN** `dev1`'s unit is enabled and active and the host profile changes
- **WHEN** the loop play converges
- **THEN** `mix lagrange.loop setup` runs and the unit is restarted once

#### Scenario: a stopped unit is started and a quiet converge leaves it {#deployment/FR-284/S3}
- **GIVEN** a unit that is not active, and then one that is active with nothing moved
- **WHEN** the loop play converges
- **THEN** the first is enabled and started and never restarted, and the second is neither restarted nor started

#### Scenario: a failed restart is named {#deployment/FR-284/S4}
- **GIVEN** `systemctl --user restart` exits 1 for `dev1`'s active unit after the checkout moved
- **WHEN** the loop play converges
- **THEN** the play exits 0 and prints a `warning:` naming `dev1` and the unit

## ADDED Requirements

### Requirement: `deployment/FR-303` - the mirror is the only remote of record and forwards to GitHub

A loop clone and a person's checkout of a repository the loop host mirrors SHALL have the mirror as their only push target. For a repository row that names `forward:` with a URL, the loop_host play SHALL install a mirror `post-receive` hook that, as the mirror's account and in the background, pushes every ref the push updated under `refs/heads/` and `refs/tags/` to that URL, deletions included, writes the result to a log beside the mirror, and exits 0 whatever the forward returns; the next push forwards every such ref again. A row without `forward:` SHALL get no forward. The play SHALL install no credential for the forward.

#### Scenario: a push is forwarded {#deployment/FR-303/S1}
- **GIVEN** a converged mirror whose row forwards to a local bare repository
- **WHEN** `main` and `green` are pushed to the mirror, and a branch is deleted
- **THEN** the forward target holds the same `main` and `green` and no longer the branch, and the log names each ref

#### Scenario: a failed forward accepts the push {#deployment/FR-303/S2}
- **GIVEN** a forward URL that refuses every push
- **WHEN** `main` is pushed to the mirror, and the URL is then fixed and another branch pushed
- **THEN** the first push succeeds and the log names the failure; after the second, the target holds both refs

#### Scenario: a row without forward {#deployment/FR-303/S3}
- **GIVEN** a row with no `forward:`
- **WHEN** the loop play converges and `main` is pushed
- **THEN** the mirror's hook forwards nothing

### Requirement: `deployment/FR-304` - a role test never converges the host it runs on

The loop_host role SHALL write `/etc/lagrange/host-converged` on a host it converges. `LagrangeHost.LocalPlay` SHALL refuse to run, naming that file, when the file exists, so a role test run on a converged host converges nothing and fails. A role test SHALL converge only a container or a scratch directory.

#### Scenario: a converged host refuses a local play {#deployment/FR-304/S1}
- **GIVEN** the marker path set to a file that exists
- **WHEN** `LagrangeHost.LocalPlay.run/3` is called
- **THEN** it returns an error naming the file, and `ansible-playbook` is never called

#### Scenario: a scratch host runs it {#deployment/FR-304/S2}
- **GIVEN** the marker path set to a file that does not exist
- **WHEN** `LagrangeHost.LocalPlay.run/3` is called with a stub `ansible-playbook`
- **THEN** the stub runs once

## REMOVED Requirements

### Requirement: `deployment/FR-262` - the mirror hook records a request and the prepush account proves it

**Reason**: A landing proves its merged tree before the push and moves
`main` and `green` together (`coding-loop/FR-249`), so no push of `main`
needs a proof after it. In the seven days to 2026-11-10, 34 of the last 40
of those proofs were red, each step taking 1197 s to 8247 s.

**Migration**: The `post-receive` request write, `lagrange-green-request`,
`lagrange-green.path`, `lagrange-green.service` and `lagrange-green.timer`
and their tests are deleted; the loop_host play removes the units it
installed. The nightly whole proof (`deployment/FR-295`) remains the one
proof that runs after a push.
