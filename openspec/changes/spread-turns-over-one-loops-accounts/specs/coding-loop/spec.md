## ADDED Requirements

### Requirement: `coding-loop/FR-240` - every loop on a host spreads its turns over one pool of accounts

A host profile's `accounts` SHALL name the agent CLI accounts every
loop reading that profile uses, each with a `name`, optionally its
configuration directory `dir`, and optionally `turns`, the most turns
that run on it at once. Every coder and reviewer turn of every loop on
the host SHALL run on one account of the pool, with
`CLAUDE_CODE_OAUTH_TOKEN` and `ANTHROPIC_API_KEY` removed from the
turn's environment, so the account alone selects the sign-in: an account
with a `dir` SHALL run with `CLAUDE_CONFIG_DIR` set to it, and the
account with no `dir`, at most one, is the default sign-in of the loop's
user and SHALL run with `CLAUDE_CONFIG_DIR` removed, its directory being
`~/.claude` for holds and sessions. An account with a `user` is that Unix
user's default sign-in: its turns SHALL run as that user through `sudo
-n` and the host's `lagrange-as`, in the turn's checkout, failing rather
than running anywhere else when that user cannot enter it, with umask
0002, with `CLAUDE_CONFIG_DIR` removed, with the turn's other
environment passed by name, with `DOCKER_HOST` naming that user's own
engine socket, and with the prompt on standard input; its directory is
`~<user>/.claude` for holds, which the loop's user does not read, so the
loop SHALL record under the account's slot directory each session a turn
on it ran, and a resumed session recorded there SHALL run on that
account. Every loop unit SHALL run with umask 0002, so a file the loop
or a turn writes in a checkout shared with the loop group stays
writable by the group. A
turn that starts a new session SHALL take, among the accounts with no
limit hold (`coding-loop/FR-013`) and fewer running turns than their
`turns`, the one with the fewest running turns, the first in the
profile on a tie. A turn that resumes a session SHALL run on the account
whose directory holds that session, and wait for that account. Running
turns SHALL be counted across every loop that reads the same profile,
one file per running turn under the profile's `root`, as the machine
limit of `coding-loop/FR-012` counts them, and a turn SHALL take its
machine slot and its account slot together or neither. A slot file, or
the file that serialises the choice of an account, that is empty or
does not name its owner and is older than one second SHALL count as
free, and a choice file older than ten seconds SHALL be taken over with
a warning naming it, so a turn never waits silently on a file nobody
will remove. A slot file found free SHALL be moved aside under a name
of its own and checked again before it is deleted, and put back when it
is taken by then, so a slot another turn took meanwhile is never
deleted. A turn the agent
CLI refuses as not signed in SHALL, in a pool of two or more accounts
and when it resumes no session, hold that account for `limit_wait`, open
a notice for the orchestrator naming the account, and start again on
another account. When every account a turn may run on is held for not
being signed in, the turn SHALL wait for none of them: it SHALL end
refused as not signed in, with one notice for the orchestrator that
names those accounts and the command that signs one in. A profile with
no `accounts` SHALL run every turn on the loop's own environment as
before, with its tokens untouched.

#### Scenario: two turns go to two accounts {#coding-loop/FR-240/S1}
- **GIVEN** a profile whose `accounts` name `one` and `two`, and two loops on two changes reading it
- **WHEN** each loop starts a coder turn on a new session at the same time
- **THEN** one turn runs with `CLAUDE_CONFIG_DIR` naming `one`'s directory and the other with `two`'s, and neither turn's environment holds `CLAUDE_CODE_OAUTH_TOKEN`

#### Scenario: a held account is passed over {#coding-loop/FR-240/S2}
- **GIVEN** the pool `one` and `two`, and a limit hold on `one` until 18:00
- **WHEN** a loop starts a coder turn on a new session at 17:00
- **THEN** the turn starts at once on `two`

#### Scenario: a resumed session stays on its account {#coding-loop/FR-240/S3}
- **GIVEN** the pool `one` and `two`, a session whose file lies under `two`'s directory, and a hold on `two` until 18:00
- **WHEN** the loop resumes that session at 17:00
- **THEN** the turn waits until 18:00 and runs on `two`, and `status` names the hold

#### Scenario: an account at its turns waits for a slot {#coding-loop/FR-240/S4}
- **GIVEN** the pool `one` with `turns: 1` alone, and one turn running on it
- **WHEN** a second loop starts a coder turn
- **THEN** the second turn starts when the first ends, and holds no machine slot while it waits

#### Scenario: an account that is not signed in is held and skipped {#coding-loop/FR-240/S5}
- **GIVEN** the pool `one` and `two`, with `one` not signed in
- **WHEN** a loop's new-session turn is refused on `one` as not signed in
- **THEN** `one` is held for `limit_wait`, the orchestrator's inbox holds a notice naming `one`, and the turn runs on `two`

#### Scenario: no pool {#coding-loop/FR-240/S6}
- **GIVEN** a profile with no `accounts`, and `CLAUDE_CODE_OAUTH_TOKEN` in the loop's environment
- **WHEN** the loop starts a coder turn
- **THEN** the turn's environment keeps `CLAUDE_CODE_OAUTH_TOKEN` and sets no `CLAUDE_CONFIG_DIR`

#### Scenario: the default sign-in has no directory {#coding-loop/FR-240/S7}
- **GIVEN** a pool whose account `own` has no `dir` and whose account `two` has one, and `CLAUDE_CONFIG_DIR` and `CLAUDE_CODE_OAUTH_TOKEN` in the loop's environment
- **WHEN** a turn runs on `own` and is refused for quota
- **THEN** the turn's environment holds neither variable, and the hold names the loop user's `~/.claude`

#### Scenario: no account is signed in {#coding-loop/FR-240/S8}
- **GIVEN** the pool `one` and `two`, neither signed in
- **WHEN** a loop's new-session turn runs, and a second turn starts while both holds stand
- **THEN** the first turn ends refused as not signed in after trying both, the orchestrator's inbox holds one notice naming `one` and `two` and the sign-in command and no notice saying turns move to another account, and the second turn ends the same way at once without running the agent CLI

#### Scenario: a slot or choice file left by a crash {#coding-loop/FR-240/S9}
- **GIVEN** an empty slot file and an empty choice file under the profile's `root`, both two seconds old, and separately a choice file a live process wrote eleven seconds ago, and separately a slot of a dead owner that a live turn takes while another turn finds it free
- **WHEN** a turn takes its slots, or counts them
- **THEN** the empty files count as free and the turn starts, the old choice file is taken over with a warning naming it, and the live turn's slot is kept

#### Scenario: a turn on another user's default sign-in {#coding-loop/FR-240/S10}
- **GIVEN** a pool whose account `own` has no `dir` and is held until 18:00, and whose account `dev2` names `user: "dev2"`, and `CLAUDE_CONFIG_DIR` in the loop's environment
- **WHEN** a loop starts a coder turn on a new session at 17:00, and then resumes that session
- **THEN** both turns run the agent CLI through `sudo -n lagrange-as dev2` in the turn's checkout with umask 0002, without `CLAUDE_CONFIG_DIR`, with `GATEHOUSE_ACTOR=agent` and the prompt on standard input, and the resumed turn runs on `dev2` although `own`'s hold has ended

#### Scenario: a loop unit writes group-writable files {#coding-loop/FR-240/S11}
- **GIVEN** a host profile with `service: :systemd`
- **WHEN** `mix lagrange.loop setup` writes the loop's unit
- **THEN** the unit's `[Service]` section holds `UMask=0002`

### Requirement: `coding-loop/FR-241` - several orchestrators drive one product loop and dispatch nothing twice

A product SHALL have one loop per host that runs it, and that loop's
watch SHALL be the only dispatcher of the product's approved changes
(`coding-loop/FR-015`). People and agent sessions, on the loop host or
elsewhere, SHALL drive it through its commands and its MCP server, which
decide against the loop's database one at a time (`coding-loop/FR-014`);
an operator's request SHALL enter as a draft or an approval on the base
branch, or as a loop command, never as an edit in the loop's checkout. A
change SHALL be claimed on the shared remote that holds the requirement
id claims (`verification/FR-1158`) as the ref `refs/claims/<change>`,
pushed without force, so that a second claimant's push is rejected. The
watch SHALL claim a change before it starts the change's loop or its
plan run, SHALL start neither for a change whose claim it does not hold,
naming the holder in `status`, and SHALL delete its own claim when the
change has no running loop or plan run. A claim older than one hour
whose holder is on this host and is gone (a loop claim whose checkout no
longer exists or whose watch, the process the claim names, no longer
runs; a lane claim whose checkout or branch no longer exists) SHALL
count as no claim, and a claimant SHALL replace it only if the ref still
names the claim it read; when the remote refuses the replacement, the
claimant SHALL take the claim as held by its holder and SHALL NOT try
again in that call. A claim whose holder is elsewhere
SHALL never count as gone.
`mix lagrange.loop claim CHANGE` and `mix lagrange.loop release CHANGE`
SHALL take and drop a claim for the lane checked out where they run,
`claim` refusing with the holder's name when another holds it, and
`release --force CHANGE` SHALL drop the claim whoever holds it, naming
the holder it dropped. Both SHALL refuse, taking or dropping nothing,
when the checkout's `HEAD` names no branch. When the remote does not
answer, `claim` and `release` SHALL say `no claim taken: remote did not
answer` (or `no claim dropped`) and exit non-zero, while the watch SHALL
go on starting changes as it does without claims.
`mix gatehouse.lane.new NAME --change CHANGE` SHALL claim CHANGE for
`lane/NAME` before it creates the worktree, and SHALL create nothing
when the claim is taken or the remote does not answer, saying which;
when the worktree then cannot be added, it SHALL drop the claim it took.
Each run branch SHALL have one writer, its run's
worktree, and the base SHALL move only through the lander
(`coding-loop/FR-155`).

#### Scenario: a lane's claim keeps the loop off a change {#coding-loop/FR-241/S1}
- **GIVEN** an approved change C that a lane claimed with `mix lagrange.loop claim C`
- **WHEN** the watch ticks
- **THEN** it starts no loop for C, and `status` says C waits on the claim and names its holder

#### Scenario: the loop claims what it starts {#coding-loop/FR-241/S2}
- **GIVEN** an approved change C with no claim
- **WHEN** the watch starts C's loop, and a lane then runs `mix lagrange.loop claim C`
- **THEN** `refs/claims/C` exists on the shared remote before the loop's first turn, and the lane's claim is refused naming the loop as the holder

#### Scenario: a claim ends with its loop {#coding-loop/FR-241/S3}
- **GIVEN** the watch holds the claim on C
- **WHEN** C's loop ends and the watch ticks again
- **THEN** `refs/claims/C` no longer exists on the shared remote

#### Scenario: a plan run honours a claim {#coding-loop/FR-241/S4}
- **GIVEN** an approved change C with tasks to plan, claimed by a lane
- **WHEN** the watch ticks
- **THEN** it starts no plan run for C and `status` names the holder; once the lane releases C, the next tick claims C and starts the plan run

#### Scenario: a claim whose holder is gone, and a forced release {#coding-loop/FR-241/S5}
- **GIVEN** a claim on C made two hours ago by a lane on this host whose branch has since been deleted, and a claim on D held by a lane on another host
- **WHEN** a second lane runs `mix lagrange.loop claim C` and `mix lagrange.loop claim D`, then `mix lagrange.loop release --force D`
- **THEN** C is claimed by the second lane, D is refused naming the other host, and the forced release drops D naming its former holder

#### Scenario: a remote that does not answer, and a detached HEAD {#coding-loop/FR-241/S6}
- **GIVEN** a checkout whose claims remote does not answer, and a second checkout with a detached `HEAD`
- **WHEN** `mix lagrange.loop claim C` runs in each
- **THEN** the first prints `no claim taken: remote did not answer` and exits non-zero, the second refuses naming the detached `HEAD`, and the remote holds no claim from either

#### Scenario: a lane created for a change claims it {#coding-loop/FR-241/S7}
- **GIVEN** a remote holding the claim on D by another branch, and no claim on C
- **WHEN** `mix gatehouse.lane.new a --change C` and `mix gatehouse.lane.new b --change D` run
- **THEN** `lane/a` exists and holds the claim on C, and `lane/b` is refused naming D's holder and no worktree or branch for it exists; `mix gatehouse.lane.new c --change E --base nothing` fails and leaves no claim on E

#### Scenario: a loop claim whose watch has ended {#coding-loop/FR-241/S8}
- **GIVEN** a claim on C made two hours ago on this host by the watch of a checkout that still exists, whose process has ended, and a claim on D made as long ago by a watch that still runs
- **WHEN** a lane runs `mix lagrange.loop claim C` and `mix lagrange.loop claim D`
- **THEN** C is claimed by the lane, and D is refused naming the watch

#### Scenario: a replacement the remote refuses {#coding-loop/FR-241/S9}
- **GIVEN** a claim on C that has lapsed, on a remote that refuses every update of an existing claim
- **WHEN** a lane claims C
- **THEN** the claim returns once, refused naming the lapsed holder, and the remote still holds that claim

## MODIFIED Requirements

### Requirement: `coding-loop/FR-013` — a spent subscription pauses its account's loops, it does not fail the task

When a coder, reviewer or planner session ends refused for `:rate_limit` or
`:quota` (`model-access/FR-066`), whether the agent CLI wrote a structured
refusal or only printed its usage limit line and exited, the loop SHALL NOT
count the turn against the task's repair bound and SHALL NOT end as harness
fault. It SHALL hold the refused turn's account until the refusal's reset
time, or for the configured `limit_wait` when the refusal names none, so that
no loop on the host starts a session on that account (`coding-loop/FR-011`),
and SHALL NOT hold another account. An account is the agent CLI's
configuration directory (`CLAUDE_CONFIG_DIR`, else `~/.claude`), where its
sign-in and its usage limit live; with a pool (`coding-loop/FR-240`) a refused
new session starts again at once on another account. A reset already past
SHALL retry at once. When every account the turn may use is held, the turn
SHALL start no session and SHALL never wait in place: it SHALL end at once as
refused, the coder's run parked with the ask `limit refused: ` and the time
the hold ends, its turn slot and its loop slot freed, and a reviewer's finish
SHALL end the run without a person's question. The loop SHALL open a notice
for the orchestrator (`coding-loop/FR-054`) with the reason and the time the
hold ends. The watch's settle pass (`coding-loop/FR-1927`) SHALL run one probe
session (one turn, no tools, the fallback model, through the same accounts and
holds) on a tick where a run parked by a refusal has waited its settle age,
and SHALL retry those runs only when the probe ended with an answer and no
refusal; a refused probe holds its account as a refused turn does. A turn
refused three times in a row with a reset already past (from a rejected
`rate_limit_event` or read from the result text), each retried at once,
SHALL end as a harness fault and a notice naming the refusal's text.
With providers declared the hold is the refused turn's provider
(`coding-loop/FR-184`), and a `:quota` reset later than
`loop: [switch_after:]`, or none, ends the batch for the next pick
(`coding-loop/FR-185`) instead of parking its run.
A turn whose result text is the agent CLI's usage-limit line or a billing
refusal (the account cannot use its subscription), whether or not the
result is marked an error, SHALL be read as refused: `:quota` for a
billing refusal and the limit's kind otherwise. Such a turn SHALL never
count as a finished turn, a converged task or a run's result; its account
SHALL be held as above and passed over by the pool, and the notice SHALL
open within 5 minutes of the refusal, once per account and refusal.

#### Scenario: a limit mid-change {#coding-loop/FR-013/S1}
- **GIVEN** a task whose first check failed, or an agent CLI that prints "You've hit your 5-hour limit" and exits 1
- **WHEN** its repair turn is refused for `:quota` with a reset at 18:00, or the fake CLI is called
- **THEN** the turn ends at once with the run waiting on the ask `limit refused: ` naming 18:00, the task's repair count unchanged, the account held until 18:00, the orchestrator's inbox holding a notice with the reason and 18:00, no second session started and no harness fault

#### Scenario: the other loops on the account {#coding-loop/FR-013/S2}
- **GIVEN** two loops on one account
- **WHEN** a coder turn of the first is refused for `:quota`
- **THEN** the second starts no session until the same reset time and parks its run at once, and its turn in progress completes

#### Scenario: no reset time {#coding-loop/FR-013/S3}
- **GIVEN** `limit_wait` set to 10 minutes
- **WHEN** a coder turn is refused for `:rate_limit` with no reset time
- **THEN** the account is held for 10 minutes and the run is parked at once on the refusal

#### Scenario: a loop on another account keeps running {#coding-loop/FR-013/S4}
- **GIVEN** a hold for a refusal on one account and a loop running on another account
- **WHEN** the second loop starts a coder turn
- **THEN** the turn starts at once, and `status` lists the hold with the account it belongs to

#### Scenario: a refusal that repeats past its reset ends as a fault {#coding-loop/FR-013/S5}
- **GIVEN** a coder turn refused for a limit three times in a row, each with a reset already past
- **WHEN** the third refusal is read
- **THEN** the run ends as a harness fault and a notice names the refusal's text; a rejected event with a future reset parks the run instead and is never a fault

#### Scenario: a refused new session moves to another account of the pool {#coding-loop/FR-013/S6}
- **GIVEN** the pool `one` and `two` and a new-session coder turn running on `one`
- **WHEN** the turn is refused for `:quota` with a reset at 18:00
- **THEN** `one` is held until 18:00, and the turn starts again at once on `two`

#### Scenario: a billing refusal in a result not marked an error is no finished turn {#coding-loop/FR-013/S7}
- **GIVEN** the pool `one`, `two` and `three`, none held, and a coder turn on `one` whose stream ends with a result, `is_error` false, whose text says the account cannot use its Claude subscription
- **WHEN** the runner reads the turn, the turn starts again on `two`, and that turn ends with a result whose text says it hit the Claude limit
- **THEN** neither turn counts as finished and no task converges or ticks from them, `one` is held as `:quota` and `two` as refused, the turn starts again on `three`, and the orchestrator's inbox holds one notice per held account within 5 minutes

#### Scenario: the watch retries a refused run once a probe is accepted {#coding-loop/FR-013/S8}
- **GIVEN** a run parked on `limit refused: ` older than the settle age
- **WHEN** the settle pass runs with a probe the CLI refuses, then with one it answers
- **THEN** the first pass leaves the run waiting and the refused probe holds its account; the second retries the run; a tick with no such run runs no probe

#### Scenario: a refused review ends at once {#coding-loop/FR-013/S9}
- **GIVEN** a reviewer session refused for a limit, or a review on a held account
- **WHEN** the review runs
- **THEN** it answers `unknown` naming the refusal at once, starts no second session and asks no person

### Requirement: `coding-loop/FR-140` - a host profile sets only where and how much, never how

Every host SHALL run the same loop code with the product's `loop:`
settings read from the base. The loop SHALL read a host profile from
the file `LAGRANGE_LOOP_HOST` names, or from
`$XDG_CONFIG_HOME/lagrange/loop_host.exs` when the variable is unset,
and SHALL use every default when no file exists. The profile SHALL hold
only the keys `name`, `root`, `database`, `service`, `docker_host`,
`lanes`, `plan`, `weekly_tokens`, `reserve` and `accounts`; the loop
SHALL refuse to start on a profile holding any other key, naming the key
and the file. `accounts` SHALL be a list of keyword lists, each with a
`name`, optionally an absolute `dir` or a Unix user name `user` but not
both, and optionally a positive integer `turns`, no two with the same
`name`, `dir` or `user` and at most one with neither `dir` nor `user`;
the loop SHALL refuse any other shape, naming the entry. A profile `docker_host`, a non-empty string,
SHALL be exported as `DOCKER_HOST` to every process the loop starts, and
a profile without it SHALL export none. A profile value for `lanes`,
`plan`, `weekly_tokens` or `reserve` SHALL replace the `loop:` value on
that host only, and `status` SHALL print the profile's path, each value
it supplied beside the value it replaced, and each account's name.

#### Scenario: a behaviour key in the profile {#coding-loop/FR-140/S1}
- **GIVEN** a host profile holding `repairs: 5`
- **WHEN** `mix lagrange.loop watch` starts
- **THEN** it refuses, naming `repairs` and the profile's path, and no run starts

#### Scenario: no profile {#coding-loop/FR-140/S2}
- **GIVEN** no file at the profile path and `LAGRANGE_LOOP_HOST` unset
- **WHEN** `status --json` runs
- **THEN** the profile block names no file, `root` is the checkout's sibling `_loop`, `service` is `none`, and the budgets equal the `loop:` values

#### Scenario: a budget from the profile {#coding-loop/FR-140/S3}
- **GIVEN** `loop: [lanes: 3]` on the base and a profile holding `lanes: 1`
- **WHEN** `status --json` runs
- **THEN** it reports lanes 1 from the profile beside 3 from `loop:`, and no second turn starts while one runs

#### Scenario: a container engine socket in the profile {#coding-loop/FR-140/S4}
- **GIVEN** a host profile holding `docker_host: "unix:///run/user/1001/docker.sock"`
- **WHEN** the loop starts a process
- **THEN** that process's environment holds `DOCKER_HOST` with that value, and a profile without `docker_host` leaves `DOCKER_HOST` as it was

#### Scenario: a malformed account {#coding-loop/FR-140/S5}
- **GIVEN** a host profile whose `accounts` hold `[name: "one", dir: "relative/dir"]`, and another whose `accounts` hold two entries with no `dir`
- **WHEN** `mix lagrange.loop watch` starts on each
- **THEN** each refuses, naming `accounts`, the entry (`one`, then the second entry with no `dir`) and the profile's path; a profile with one entry with no `dir` loads

#### Scenario: an account that is another user's sign-in {#coding-loop/FR-140/S6}
- **GIVEN** a host profile whose `accounts` hold `[name: "own"]` and `[name: "dev2", user: "dev2"]`, and another whose entry holds both `user: "dev2"` and `dir: "/srv/claude/dev2"`
- **WHEN** `mix lagrange.loop watch` starts on each
- **THEN** the first loads with `dev2`'s user and no `dir`, and the second refuses naming `accounts` and the entry `dev2`
