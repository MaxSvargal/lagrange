## ADDED Requirements

### Requirement: `deployment/FR-491` - one estate file declares every host and repository

The estate SHALL be one file, `ops/platform.exs` of the host repository,
holding a map with the keys `version`, `remotes`, `hosts` and `repos`, and
`Gatehouse.Estate` SHALL read it without evaluating code: only literal maps,
keyword lists, lists, strings, atoms, integers and booleans. A host entry
SHALL hold `address` and `user`, and MAY hold `loop_owner` (default the
user), `mirror_root` (default `/srv/git`), `loops`, `prepush: [dir:,
seats:]` and `steward: [checkouts:]`. A repository entry SHALL hold `role`
(`:platform`, `:product` or `:library`) and MAY hold `host`, `branch`
(default `"main"`), `public`, `forward` (`[to: :public]` or
`[never: REASON]`, with no key path: a forward's key sits at the fixed path
`deployment/FR-468` gives it), `pins` (a repository name to `[raise: :manual]` or
`[raise: :after_green_main]`), `loop`, `prepush`, `checkout`, `staging:
[serve: NAME, deploy_on: BRANCH]` and `steward` (policy entries without
`repo:`). `remotes` SHALL name the workstation remote of the mirror and of
the public repository, defaults `server` and `origin`. A repository's
mirror URL SHALL be `USER@ADDRESS:MIRROR_ROOT/NAME.git` of its host, and
its consumers SHALL be the repositories whose `pins` name it; consumers are
derived, never declared. The reader SHALL refuse, naming the file and the
key path: an unknown key, an expression that is not a literal, a `host` or
a pin that names nothing declared, a `forward` with neither `to:` nor a
non-empty `never:` reason, and any string that holds a password in a URL
or key material (`-----BEGIN`).

#### Scenario: an estate reads into connection facts {#deployment/FR-491/S1}
- **GIVEN** an estate with host `dev` (`address: "host.test"`, `user: "op"`, `prepush: [dir: "/home/op/prepush", seats: 2]`), repository `kit` (`role: :platform`, `host: "dev"`, `forward: [to: :public]`) and repository `shop` (`role: :product`, `host: "dev"`, `pins: [kit: [raise: :manual]]`, `forward: [never: "a person pushes"]`)
- **WHEN** `Gatehouse.Estate` reads it
- **THEN** `shop`'s mirror URL is `op@host.test:/srv/git/shop.git` and its branch `main`, `kit`'s consumers are `["shop"]`, and `shop`'s forward is `never` with its reason

#### Scenario: a wrong key is refused by its path {#deployment/FR-491/S2}
- **GIVEN** four estates: one with `repos.shop.hots`, one whose `shop` names `host: "nowhere"`, one with `forward: [never: ""]`, and one with `public: "https://u:pw@git.test/shop.git"`
- **WHEN** each is read
- **THEN** each is refused naming the file and, in turn, `repos.shop.hots`, `repos.shop.host`, `repos.shop.forward` and `repos.shop.public`

#### Scenario: no code runs while reading {#deployment/FR-491/S3}
- **GIVEN** an estate holding `File.touch!(MARKER)` as a value
- **WHEN** it is read
- **THEN** it is refused naming the line of the expression, and `MARKER` does not exist

### Requirement: `deployment/FR-492` - every command finds the same estate and its own repository

`Gatehouse.Estate.locate/1` SHALL take the estate from the first that
exists of: the file `LAGRANGE_ESTATE` names; the host copy
`/etc/lagrange/platform.exs`; the file `estate:` names in the workstation
pointer (`$XDG_CONFIG_HOME/lagrange/estate.exs`, else
`~/.config/lagrange/estate.exs`). The pointer SHALL hold only `estate:` (a
path), `root:` (the directory of the checkouts, default the parent of the
current repository's main checkout) and `dirs:` (a repository name to a
directory); a repository's directory on this machine SHALL be its `dirs:`
entry, else its `dir` in the estate, else `ROOT/NAME`. The current
repository SHALL be the estate repository whose mirror URL or public URL
equals the URL of one of the checkout's remotes, else the one named as the
checkout's directory, and the answer SHALL name the rule that matched. The
pointer SHALL hold no address, user name, key, password or token. With no
estate found, every caller SHALL keep its behaviour without an estate.

#### Scenario: a pointer finds the estate and the checkout {#deployment/FR-492/S1}
- **GIVEN** a temporary `HOME` whose pointer names an estate declaring `shop` and `dirs: %{"shop" => TMP/shop-elixir}`, and a checkout at `TMP/shop-elixir` whose `server` remote is `shop`'s mirror URL
- **WHEN** `locate` runs from that checkout
- **THEN** it returns the pointer's estate, repository `shop` matched by its remote URL, and directory `TMP/shop-elixir`

#### Scenario: the order of the sources {#deployment/FR-492/S2}
- **GIVEN** a host copy holding estate A, a pointer naming estate B, and `LAGRANGE_ESTATE` naming estate C
- **WHEN** `locate` runs with all three, then without `LAGRANGE_ESTATE`, then without the host copy
- **THEN** it returns C, then A, then B, each naming its source

#### Scenario: no estate keeps today's behaviour {#deployment/FR-492/S3}
- **GIVEN** no `LAGRANGE_ESTATE`, no host copy and no pointer
- **WHEN** `mix lagrange.platform check` runs in a checkout
- **THEN** it prints `warn estate` naming the pointer's path, with `mix lagrange.platform connect --estate PATH` as the next step, and exits 0

### Requirement: `deployment/FR-459` - the host's connection rows, policy and copy are generated from the estate

When a host repository holds `ops/platform.exs`, `mix lagrange.host.playbook`
SHALL write `inventory/group_vars/all/platform.yml` and the host entries of
`inventory/hosts.yml` from it, each with a header naming the estate as its
source: per repository on that host its name, branch, `prepush`, `watch`
(from `loop`), `checkout`, its forward row (for `to:`) and its insteadOf
rewrite from the public URL to the mirror; the steward policy entries of
each repository with `repo:` set to its name; and each host's address and
user as `ansible_host` and `ansible_user`. `LagrangeHost.LoopRows` SHALL
merge the generated keys with the hand-written `lagrange_loop_repos` row of
the same name, and the playbook and `--check` SHALL refuse, naming the
repository, the key and both files, a key that both declare, and a
hand-written steward entry whose `repo:` the estate gives steward entries.
The `loop_host` role SHALL install the estate as `/etc/lagrange/platform.exs`,
owner root, mode 0644, with a first line naming the host repository's
commit. A second run SHALL change nothing. Without `ops/platform.exs` the
playbook SHALL write what it writes today.

#### Scenario: rows, policy and address come from the estate {#deployment/FR-459/S1}
- **GIVEN** a host repository with `ops/host.exs` of kind `:loop_host` and the estate of `deployment/FR-491/S1`, where `shop` also holds one steward entry
- **WHEN** `mix lagrange.host.playbook` runs twice
- **THEN** `platform.yml` holds a `kit` row with its forward and the rewrite of its public URL to `/srv/git/kit.git`, a `shop` row with no forward, and a policy entry with `repo: "shop"`; `hosts.yml` holds `ansible_host: host.test` and `ansible_user: op`; and the second run changes no file

#### Scenario: a key declared twice is refused {#deployment/FR-459/S2}
- **GIVEN** the host repository of S1 whose hand-written `lagrange_loop_repos` row `shop` also sets `branch`
- **WHEN** `mix lagrange.host.playbook --check` runs
- **THEN** it exits non-zero naming `shop`, `branch`, `ops/platform.exs` and the inventory file of the row

#### Scenario: the role installs the host copy {#deployment/FR-459/S3}
- **GIVEN** the generated variables of S1
- **WHEN** the `loop_host` role's tasks are read
- **THEN** one `copy` task installs the estate at `/etc/lagrange/platform.exs` with owner root and mode `0644`, and no `command` or `shell` task writes that path

### Requirement: `deployment/FR-460` - `mix lagrange.platform show` prints the resolved facts

`mix lagrange.platform show [REPO] [--json]` SHALL print, for REPO or the
current repository: the estate's path and the source it was found by, the
repository's role, host, branch, mirror URL, public URL, forward, pins with
their raise modes, consumers, its directory on this machine and, for a
`prepush` repository, its seat clones on the host. `--json` SHALL print the
same as one object with stable keys. An unknown REPO SHALL exit 1 naming
the declared repositories. Unknown flags SHALL be refused.

#### Scenario: facts of one repository {#deployment/FR-460/S1}
- **GIVEN** the estate of `deployment/FR-491/S1` found through a pointer
- **WHEN** `mix lagrange.platform show shop --json` runs
- **THEN** the object names the pointer as the source, `mirror_url` `op@host.test:/srv/git/shop.git`, `consumers` `[]`, the pin of `kit` with `manual`, and the forward `never` with its reason

#### Scenario: an undeclared repository {#deployment/FR-460/S2}
- **GIVEN** the same estate
- **WHEN** `mix lagrange.platform show nope` runs
- **THEN** it exits 1 naming `kit` and `shop`

### Requirement: `deployment/FR-461` - `mix lagrange.platform check` reports every connection as a row with its fix

`mix lagrange.platform check [--repo R] [--host H] [--json]` SHALL print
one row per connection as `ok|warn|fail NAME DETAIL` through
`LagrangeHost.Report`, each `warn` and `fail` row followed by a `next:`
line naming the one command or edit that fixes it, then the count of each
status. It SHALL write no file, ref, remote or host state: it reads remote
branch heads by `git ls-remote` and each host's facts by one SSH command
per host with a connect timeout of 10 s. An unreachable host SHALL give one
`fail host:NAME` row naming the first line of the error, and each row of
that host SHALL be `warn` with `not read`. `--repo` and `--host` SHALL keep
only the rows of that repository or host, `--json` SHALL print the rows as
objects with `status`, `name`, `detail` and `next`, and the exit code SHALL
be 1 when any row fails, else 0. Unknown flags SHALL be refused.

#### Scenario: one SSH command per host, a fix for every failure {#deployment/FR-461/S1}
- **GIVEN** an estate of two repositories on host `dev`, their checkouts, and a stub `ssh` on `PATH` that records each call and prints a scripted host report
- **WHEN** `mix lagrange.platform check` runs
- **THEN** the stub was called once, every row has the form `STATUS NAME DETAIL`, every `warn` and `fail` row is followed by a `next:` line, and the exit code is 1 exactly when a row is `fail`

#### Scenario: an unreachable host {#deployment/FR-461/S2}
- **GIVEN** the estate of S1 and a stub `ssh` that prints `ssh: connect to host host.test port 22: Connection refused` and exits 255
- **WHEN** the check runs
- **THEN** it prints `fail host:dev` naming `Connection refused`, the host's rows are `warn` with `not read`, and the workstation rows are still read

#### Scenario: the check writes nothing {#deployment/FR-461/S3}
- **GIVEN** the checkouts of S1
- **WHEN** the check runs
- **THEN** each checkout's `git status --porcelain`, `git for-each-ref` output and `.git/config` are byte-identical before and after

### Requirement: `deployment/FR-462` - the workstation rows: remote, upstream, ahead, pin and consumer

For each estate repository with a checkout on this machine the check SHALL
report:
`remote:REPO` - `ok` when the mirror remote's URL, its SSH alias resolved
by `ssh -G`, has the declared address, user and path; `warn` naming both
users when only the user differs; `fail` when the remote is missing or the
address or path differs.
`upstream:REPO` - `ok` when the base branch's upstream is
`MIRROR_REMOTE/BRANCH`; else `fail` naming the upstream it has.
`ahead:REPO` - `warn` naming the count and up to three subjects when the
local base branch holds commits the mirror's branch head lacks, with "run
the gates on BRANCH and carry it into the next train by merge" as the next
step; `warn` naming `git fetch` when the mirror's head is not a local
object; else `ok`.
`pin:CONSUMER/DEP` for each pin - `fail` when `mix.exs`'s `ref:` and the
`mix.lock` commit differ, or when the pinned commit is not in the history
of the dependency's mirror branch as last fetched in its checkout; `warn`
when the dependency follows a branch with no commit, or when the pin is
behind that branch's head, naming the count and the raise mode; else `ok`.
`consumer:REPO/CONSUMER` for each consumer - `ok` when its directory is a
checkout; `warn` naming the directory when it is not, except on a host
copy, where a consumer with no checkout on that host is `ok` with "not on
this host by declaration".
The next step of `remote:` and `upstream:` SHALL be `mix lagrange.platform
connect --repo REPO`; of a stale pin of a `:platform` repository
`mix lagrange.upgrade SHA`, else an edit of `ref:` followed by
`mix deps.update DEP`; of a missing consumer `git clone MIRROR_URL DIR`.

#### Scenario: a user that drifts and a remote that is missing {#deployment/FR-462/S1}
- **GIVEN** host `dev` with user `op`, a stub `ssh` that serves `/srv/git/NAME.git` from a temporary directory of bare repositories, checkout `kit` whose `server` is `op@host.test:/srv/git/kit.git`, checkout `shop` whose `server` is `op2@host.test:/srv/git/shop.git`, and checkout `lib` with no `server` remote
- **WHEN** the check runs
- **THEN** it prints `ok remote:kit`, `warn remote:shop` naming `op2` and `op`, and `fail remote:lib`, the last two with `mix lagrange.platform connect --repo` as their next step

#### Scenario: a base that tracks the public repository {#deployment/FR-462/S2}
- **GIVEN** checkout `shop` whose `main` tracks `origin/main`
- **WHEN** the check runs
- **THEN** it prints `fail upstream:shop` naming `origin/main`

#### Scenario: commits the mirror lacks {#deployment/FR-462/S3}
- **GIVEN** checkout `shop` whose `main` holds two commits the mirror's `main` lacks
- **WHEN** the check runs
- **THEN** it prints `warn ahead:shop` naming `2` and both subjects, and `main` is unchanged

#### Scenario: a pin that disagrees, one that is stale and one with no commit {#deployment/FR-462/S4}
- **GIVEN** three consumers of `kit` (a `:platform` repository): `shop` with `ref: A` in `mix.exs` and commit B in `mix.lock`; `tool` pinned to A on both, three commits behind `kit`'s mirror `main` with `raise: :manual`; and `app` whose `mix.exs` names `branch: "main"`
- **WHEN** the check runs
- **THEN** it prints `fail pin:shop/kit` naming A and B, `warn pin:tool/kit` naming `3` and `manual` with `mix lagrange.upgrade` and `kit`'s head as its next step, and `warn pin:app/kit` naming the branch and that no commit is pinned

#### Scenario: a consumer that is not on this machine {#deployment/FR-462/S5}
- **GIVEN** `kit` with consumers `shop`, checked out, and `tool`, whose directory does not exist
- **WHEN** the check runs on the workstation, then with a host copy in place of the pointer
- **THEN** the first run prints `ok consumer:kit/shop` and `warn consumer:kit/tool` naming the directory and `git clone`; the second prints `ok consumer:kit/tool` with "not on this host by declaration"

### Requirement: `deployment/FR-463` - the mirror rows: host, forward, insteadOf, converge and address

From each host's report the check SHALL print:
`host:HOST` - `ok` naming the time of the converge marker, or the `fail` of
`deployment/FR-461`.
`forward:REPO` for each repository with a `public` URL - `ok` naming the
reason for `never`; for `to:`, `fail` when the mirror has no `post-receive`
hook, `warn` naming both commits and the last line of `forward.log` when the
mirror's branch head and the public head differ, else `ok`; `warn`
`undeclared` when the estate gives no `forward`.
`insteadof:HOST` - `fail` when `/etc/lagrange-loop.gitconfig` lacks the
rewrite of a declared public URL, `warn` naming the file and line when the
loop owner's global git config holds the same rewrite again, else `ok`.
`converge:HOST` - `fail` when the host copy is missing, `warn` when its
content differs from the estate the check read, `warn` naming the count
when the Lagrange commit of the converge marker is behind the Lagrange
mirror's branch head, else `ok`.
`address:REPO` - one `warn` for each line of a tracked file of a checkout
on this machine that holds a declared host's address, naming the file and
line, except Markdown files, files under `openspec/`, the estate and the
files generated from it.
The next step of a missing hook, rewrite or copy SHALL be `mix
host.converge`; of a repeated rewrite `git config --global --unset
url.MIRROR.insteadOf PUBLIC` as the loop owner; of an address "read it
from `mix lagrange.platform show --json`"; of an undeclared forward an
edit of the repository's `forward:` in the estate.

#### Scenario: a hook the converge removed {#deployment/FR-463/S1}
- **GIVEN** `kit` with `forward: [to: :public]`, `shop` with `forward: [never: "a person pushes"]`, `lib` with a `public` URL and no `forward`, and a host report with no `post-receive` hook for `kit`
- **WHEN** the check runs
- **THEN** it prints `fail forward:kit` with `mix host.converge` as its next step, `ok forward:shop` naming the reason, and `warn forward:lib` naming `undeclared`

#### Scenario: a rewrite written twice {#deployment/FR-463/S2}
- **GIVEN** a host report whose `/etc/lagrange-loop.gitconfig` holds the rewrite of `kit`'s public URL and whose loop owner's `~/.gitconfig` holds it again at line 7
- **WHEN** the check runs
- **THEN** it prints `warn insteadof:dev` naming `~/.gitconfig:7` and the `git config --global --unset` command

#### Scenario: an address in code, not in prose {#deployment/FR-463/S3}
- **GIVEN** checkout `shop` with tracked `tools/lane.ex` holding `host.test` on line 12 and tracked `docs/host.md` holding it too
- **WHEN** the check runs
- **THEN** it prints `warn address:shop` naming `tools/lane.ex:12`, and no row names `docs/host.md`

#### Scenario: a host copy older than the estate {#deployment/FR-463/S4}
- **GIVEN** a host report whose `/etc/lagrange/platform.exs` differs from the estate the check read
- **WHEN** the check runs
- **THEN** it prints `warn converge:dev` with `mix host.converge` as its next step

### Requirement: `deployment/FR-464` - the loop rows: seats, steward, staging and stream

From each host's report the check SHALL print:
`seats:REPO` for each `prepush` repository - `ok` naming the seat clones
when the host holds one clone per declared seat and the shared pass store
`MIRROR_ROOT/REPO.passes` (`deployment/FR-263`); else `fail` naming what is
missing.
`steward:REPO` for each repository with steward entries - `fail` when the
host holds no steward checkout of it, `fail` naming the last pass, or
`never`, when the steward's action log has no pass of it in the last 24
hours, else `ok` naming the last pass.
`staging:REPO` for each repository with `staging:` - `fail` when the host
has no serve row of its `serve` name, `warn` naming both commits and the
age when the commit at `refs/deploy/staging` of its steward checkout is not
the newest `main` row of the verdict stream whose status is `green`, else
`ok`.
`stream:HOST` - `warn` naming each repository name and its row count when
the last 1000 rows of the verdict stream name a repository the estate does
not declare, else `ok`.
The next step of a missing seat or steward checkout SHALL be `mix
host.converge`; of a steward with no pass `mix host.logs lagrange-steward
--host HOST`; of an undeclared stream name "give the writer of rows
naming REPO its own stream path".

#### Scenario: a missing seat {#deployment/FR-464/S1}
- **GIVEN** `shop` with `prepush: true` on a host whose prepush seats are 2, and a host report with the clone `prepush/shop` and no `prepush/shop-2`
- **WHEN** the check runs
- **THEN** it prints `fail seats:shop` naming `prepush/shop-2` and `mix host.converge`

#### Scenario: a steward entry that never passes {#deployment/FR-464/S2}
- **GIVEN** `kit` and `shop` each with a steward entry, and a host report with steward checkouts of both, 96 pass rows of `kit` in the last day and none of `shop`
- **WHEN** the check runs
- **THEN** it prints `ok steward:kit` naming its last pass and `fail steward:shop` naming `never` and `mix host.logs lagrange-steward`

#### Scenario: staging behind a green main {#deployment/FR-464/S3}
- **GIVEN** `shop` with `staging: [serve: "shop"]`, a serve row `shop`, a deploy ref at C1 and a newer `green` `main` row for C2
- **WHEN** the check runs
- **THEN** it prints `warn staging:shop` naming C1, C2 and the age of C2's row

#### Scenario: fixture names in the stream {#deployment/FR-464/S4}
- **GIVEN** a host report whose last 1000 verdict rows hold 126 rows of repository `fixture`, 1 of `product` and the rest of `kit`
- **WHEN** the check runs
- **THEN** it prints `warn stream:dev` naming `fixture` with 126 and `product` with 1, and no row names `kit`

### Requirement: `deployment/FR-465` - `mix lagrange.platform connect` fixes the workstation's wiring only

`mix lagrange.platform connect [--repo R] [--estate PATH] [--dry-run]`
SHALL, for each estate repository with a checkout on this machine (or for
R), add the mirror remote or set its URL to the mirror URL, fetch the base
branch from it, and set the branch's upstream to `MIRROR_REMOTE/BRANCH`.
With `--estate PATH` it SHALL first write `estate:` into the pointer,
keeping its other keys. It SHALL print each change as the command it ran,
and `nothing to change` for a repository already connected. It SHALL
refuse a directory whose remotes match none of the repository's mirror and
public URLs, naming the directory, and go on with the others. It SHALL NOT
push, change any remote but the mirror remote, move a branch, touch the
index or the work tree, converge, raise a pin or write a key. `--dry-run`
SHALL print the commands and run none.

#### Scenario: a checkout wired to GitHub is connected {#deployment/FR-465/S1}
- **GIVEN** checkout `shop` whose `server` is `op2@host.test:/srv/git/shop.git` and whose `main` tracks `origin/main`, with the stub `ssh` of `deployment/FR-462/S1`
- **WHEN** `mix lagrange.platform connect` runs twice
- **THEN** after the first run `server` is the declared mirror URL, `main` tracks `server/main`, `refs/heads/main` and `origin` are unchanged, and the output names the commands it ran; the second run prints `nothing to change`

#### Scenario: a dry run changes nothing {#deployment/FR-465/S2}
- **GIVEN** the checkout of S1 before the first run
- **WHEN** `connect --dry-run` runs
- **THEN** it prints the same commands and `.git/config` is byte-identical

#### Scenario: a foreign checkout is left alone {#deployment/FR-465/S3}
- **GIVEN** a directory at `shop`'s place whose only remote is `https://elsewhere.test/other.git`, and checkout `kit` that needs its upstream set
- **WHEN** `connect` runs
- **THEN** it refuses `shop` naming the directory, connects `kit`, and exits 1

#### Scenario: the pointer is written once {#deployment/FR-465/S4}
- **GIVEN** no pointer
- **WHEN** `connect --estate TMP/host/ops/platform.exs` runs
- **THEN** the pointer holds `estate:` with that path and nothing else, and `mix lagrange.platform show --json` names the pointer as its source
