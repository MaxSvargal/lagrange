## Context

`drive-a-loop-from-a-chat-within-limits` serves the loop over MCP on
standard input and output, so a chat reaches it as
`ssh server 'cd /srv/product && mix lagrange.loop mcp'`, and its roles
table names a person and an orchestrator without saying which person.
`run-the-loop-the-same-on-every-host` keeps the loop alive as a service
of one account per checkout and gives the host profile a closed key list
(`coding-loop/FR-140`). `host-owns-the-machine` makes the machine a host
repo with one row per tenant. `keep-people-on-the-specs-and-agents-on-the-code`
records the approver as `Person:` from git configuration and states the
gap this change narrows.

On the shared server each tenant has a service account (here
`resher-loop`) that owns the checkout, the loop's database credentials
and the `watch` unit. Each team member has their own account (`alice`,
`bob`) and SSH key. Their chats run on their own machines.

## Goals / Non-Goals

**Goals:** a person name on every act that the person cannot choose; one
list per tenant of who may drive and who may approve; the person's items
reaching the person who owns the change.

**Non-Goals:** see the proposal. At design level: no daemon, socket or
protocol beside the MCP server the loop already serves.

## Decided

- **A person's key reaches only the wrapper by default.** Decided
  2026-11-06 by the orchestrator: each key line is `restrict` plus the
  forced command, and a shell is a separate, explicit grant in the host
  repo, written in the person's rights row (D8). Reason: least
  privilege; a loop operator does not need a shell.
- **`on_wait` names the change owner as `owner`, and the addressees are
  merged.** Decided 2026-11-06 by the orchestrator: this change's key is
  `owner`; `give-each-capability-an-owner` adds `capability_owners`; the
  `addressees` are their union with duplicates removed, the change owner
  first (D5). Neither key replaces the other. Reason: one input states
  every person to notify, and nobody is notified twice.
- **A capability owner's email joins to the rights row.** Decided
  2026-11-06 by the orchestrator: products name capability owners by
  email in `.gatehouse.exs`, and on a host the loop finds the account
  through the rights row's `email` (D5, D7), as
  `give-each-capability-an-owner` states in `coding-loop/FR-175`.
  Reason: an email is the same on every host, an account is not.
- **An email names one account per tenant.** Decided 2026-11-06 by the
  orchestrator: the host's converge refuses a tenant's rights rows when
  two share an email, compared ignoring case, naming both accounts and
  the email (`deployment/FR-244/S7`). Reason: the join of capability
  owners to accounts must find one account, never guess between two.

## Decisions

### D1. The SSH login is the identity, and `sudo` carries it

The chat's MCP entry is `ssh alice@server lagrange-loop resher`. Three
root-owned files do the rest:

1. `/usr/local/bin/lagrange-loop` runs as `alice`. It reads
   `/etc/lagrange/loop/resher/persons.json`, refuses `alice` by name
   when the file does not list her, and otherwise runs
   `sudo -n -u resher-loop /usr/local/libexec/lagrange-loop-enter resher alice [SUBCOMMAND ARGS]`.
2. `/etc/sudoers.d/lagrange-loop-resher` holds one line per listed
   person, each fixing the tenant and that person's own account as the
   enter script's first two arguments, so `alice` can pass only `alice`.
3. `lagrange-loop-enter` runs as `resher-loop`, sets
   `LAGRANGE_LOOP_PERSON` from its second argument, changes to the
   checkout and runs `mix lagrange.loop mcp`, or the one subcommand
   given, so a person at a terminal gets the same identity.

`sudo`'s `env_reset` drops every variable the person set, so
`LAGRANGE_LOOP_PERSON` reaches the loop only from the enter script. The
loop reads the person from it only when the host profile's `persons` key
names the file; with no such key the person is the account that runs the
command, as today on a developer's machine.

Alternatives:

- A `--person` flag. Rejected: it is the caller's word, the gap itself.
- A forced command in the person's `authorized_keys` as the identity.
  Rejected: by default that file is the person's to edit. The forced
  command still limits each key to the wrapper (D8), from a key file the
  host owns, but the identity rests on the login and `sudo`, not on it.
- The `watch` process listening on a Unix socket and reading the caller's
  uid with `SO_PEERCRED`. The kernel proves the uid even against code
  running as the service account, which D2 cannot. Rejected for now: it
  adds a protocol beside MCP and a daemon contract, and the owner chose
  the `sudo` path. Revisit if coder turns cannot leave the service
  account.
- SSH certificates with principals. The same identity, plus a CA to run.

### D2. What the person name proves, and what it does not

The name tells persons apart: `alice` cannot act as `bob`, and a person
the file does not list reaches no loop. It does not tell a person from
code running as `resher-loop`. A coder turn runs as that account today,
so a coder that ignores its rules can set the variable and run a
command; the guard stays the one `drive-a-loop-from-a-chat-within-limits`
has (`GATEHOUSE_ACTOR=agent` and the harness's tool rules).
`schedule-coder-turns-across-credentials` runs each CLI turn as the
provider's own account with an environment that holds no loop database
URL; once a turn runs as an account other than the service account and
the loop's database role authenticates by password only, a coder can
reach no deciding command. Until then, `log` names the person a forged
act claimed, which is a record, not a guard.

### D3. Every act names a person and an actor

Each run event of a command gains `person` (the account) beside `actor`
(`person` or `orchestrator`) and `source` (`cli` or `mcp`,
`coding-loop/FR-14`). The runner's own events name `runner` and no
person. `log --person NAME` filters. When the loop approves a change for
a person (the MCP approve tool, `coding-loop/FR-18`), it calls
`Gatehouse.OpenSpec.Approve.approve/3` with that person: the `Person:`
trailer holds the account and the commit's author is the name and email
the persons file gives for it, never the git configuration of
`resher-loop`.

### D4. The mapping lives in the tenant's row

```yaml
# group_vars/all/tenants.yml in the host repo
lagrange_tenants:
  - name: resher
    index: 2
    domains: [resher.example]
    loop:
      account: resher-loop
      checkout: /srv/resher/checkout
      persons:
        - {account: alice, name: Alice Example, email: alice@example.org, approve: true}
        - {account: bob, name: Bob Example, email: bob@example.org}
```

Listed means may drive; `approve: true` means may decide as a person;
`shell: true` gives the account a shell (D8). The host's converge
renders the persons file (`{"tenant": "resher", "persons": [...]}`),
the sudoers drop-in and the wrapper from it (`deployment/FR-244`), in
tasks tagged `loop_access`, so a change to the rows converges them
alone. The loop reads the same file and refuses an unlisted person too,
so the wrapper is not the only gate.

A driver who is no approver keeps every act an orchestrator may take:
read commands, answers to the orchestrator's items, `pause`, `priority`,
`approve --by orchestrator` within its limits. Every act on the
escalation list (`coding-loop/FR-54`) without `--by orchestrator`, and
an approval as a person, is refused naming the approvers. So a driver's
chat is an orchestrator, and a driver at a terminal is one too.

Alternatives: the mapping in each product's repository (rejected: a
product would name who may use a machine it does not own, the asymmetry
`host-owns-the-machine` removed); Unix groups as the list (rejected: the
approve mark needs a second group per tenant, and `status` could not show
the names without reading the group database).

### D5. The owner of a change

An item for the person names the change's owner: the account in its
`.openspec.yaml` key `owner:`, else the `Person:` trailer of the commit
that last approved it, when the persons file lists that account, else
every approver of the tenant. The addressee rule of `coding-loop/FR-54`
is unchanged: this decides which person, not whether an item is the
person's. The `on_wait` input gains `owner`, a list of each owner's
`account`, `name`, `email` and `source` (`metadata`, `approver` or
`approvers`), and `addressees`, the accounts to notify, so the product's
command picks the channel. `give-each-capability-an-owner` adds
`capability_owners` beside `owner`, and `addressees` becomes the owners'
accounts followed by the capability owners' accounts, each once
(`coding-loop/FR-175`). A capability owner is an email in the product's
repository; the loop joins it to the rights row whose `email` matches to
find the account, and that join is stated in `coding-loop/FR-175`, with
an unmatched email reported by `status` and left out of `addressees`. `inbox --mine` lists the items of changes the
connected person owns, for both addressees, so a person's chat starts
with its own changes.

### D6. One loop on every host

The host profile gains one key, `persons`, the path of the persons file.
With no key the loop behaves as today on every host. The person is a
host fact, so the parity check of `coding-loop/FR-142` normalises it.
Both need a Spec Change Request on `run-the-loop-the-same-on-every-host`,
whose closed lists are its point (task 1.1).

### D7. Names other drafts align to

These are this change's choices, stated for the sibling drafts on
`lane/team-scale`; `add-a-person-to-the-host` writes the rights rows and
installs the keys in these names:

| Thing | Name | Format or form |
|---|---|---|
| Rights file | `/etc/lagrange/loop/<tenant>/persons.json`, one file per tenant, root-owned, mode 0644 | `{"tenant": "<tenant>", "persons": [{"account", "name", "email", "approve"}]}`; `approve` is a boolean, absent means `false`; no two rows share an email, ignoring case |
| Command a person's chat runs | `/usr/local/bin/lagrange-loop <tenant> [SUBCOMMAND ARGS]` | no subcommand means `mcp` |
| Entry script run through `sudo` | `/usr/local/libexec/lagrange-loop-enter <tenant> <account> [SUBCOMMAND ARGS]` | runs as the tenant's loop account |
| Sudoers drop-in | `/etc/sudoers.d/lagrange-loop-<tenant>` | one line per listed person |
| Variable the loop reads | `LAGRANGE_LOOP_PERSON` | set only by the entry script |
| Host profile key | `persons` | the rights file's path |
| Metadata key | `owner:` | an account name |
| `on_wait` input keys | `owner`, `addressees`; `capability_owners` from `give-each-capability-an-owner` | `owner`: `[{account, name, email, source}]`; `addressees`: accounts, change owners first, each once |
| Capability owner on a host | an email in the product's `.gatehouse.exs`, joined to the rights row whose `email` matches, ignoring case | stated in `coding-loop/FR-175` |
| Rights row | an entry of the tenant's `loop: persons:` in the host repo | `{account, name, email, approve, shell}`; `shell` absent means `false`, and is not written to the rights file |
| Key options of a person's key line | `restrict,command="/usr/local/bin/lagrange-loop"` | with a shell grant, `restrict,pty` and no command (D8) |
| Converge tag | `loop_access` | the tasks of `deployment/FR-244` |

One file per tenant keeps a tenant's converge from rewriting another's
rights, and JSON carries the name and email an approval commit needs.
The wrapper is itself the forced command (D8); there is no separate
gate.

### D8. A person's key reaches only the wrapper

Every key line of a listed person carries
`restrict,command="/usr/local/bin/lagrange-loop"`. `restrict` turns off
port, agent and X11 forwarding and the pty; `command=` replaces whatever
the client asked with the wrapper. Run that way, the wrapper reads the
request from `SSH_ORIGINAL_COMMAND`, splits it into words by POSIX shell
quoting without running a shell, and accepts only
`lagrange-loop TENANT [SUBCOMMAND ARGS]`; an empty request, or any other
first word, gets its usage and starts nothing. The chat's MCP entry
stays `ssh alice@server lagrange-loop resher`.

A shell is a separate grant: `shell: true` on the person's rights row in
the host repo. Its key lines carry `restrict,pty` and no command, so the
person gets a terminal and still no forwarding. An account's rows in
every tenant agree on `shell`, or the converge refuses naming the
account: a shell belongs to the account, not to one tenant.

This change owns the key options and the wrapper's parsing.
`add-a-person-to-the-host` creates the account and installs its keys,
with these options, in a root-owned key file.

Alternative: an `sshd_config` `Match User` block with `ForceCommand`.
Rejected: it puts the person list into `sshd`'s configuration and needs
a reload on every add, where a key line travels with its key.

## Reuse record

- `Lagrange.Engine.Mcp` and the loop's MCP server of `coding-loop/FR-9`:
  the wrapper ends in the same `mix lagrange.loop mcp`; nothing new on
  the wire.
- `Gatehouse.OpenSpec.Approve.approve/3`, which already takes `person:`
  for the runner's rule approvals; the loop passes the account.
- `Gatehouse.OpenSpec.Metadata` for the `owner:` key.
- `GATEHOUSE_ACTOR` of `verification/FR-1003`, unchanged; the person is a
  separate fact from the actor kind.
- `LagrangeHost.load/1`, the tenant rows of `host-owns-the-machine` and
  the `accounts` role, which already creates per-tenant accounts and
  writes root-owned files under `/etc/lagrange/`.
- `visudo -cf`, the standard check of a sudoers file before install.
- Not `lagrange_kernel` actors or members: the loop is a dev tool with no
  members (`drive-a-loop-from-a-chat-within-limits`, "A command, not a
  channel").

## Risks / Trade-offs

- [A misrendered sudoers file locks out sudo] The converge checks the
  drop-in with `visudo -cf` before moving it into place, and writes only
  its own file under `/etc/sudoers.d/`.
- [Code running as the service account poses as a person] D2. Closed
  for CLI turns by `schedule-coder-turns-across-credentials`; an `api`
  turn's tools still run in the loop's process.
- [The persons file lists names on the machine] It holds accounts, names
  and email addresses, no secret; it is readable so the wrapper can
  refuse before `sudo`. A host that must hide it gives the file to a
  group of the listed accounts.
- [A person leaves the team] Removing the row removes the sudoers line
  at the next converge; until then the person can still drive.
  `host-owns-the-machine`'s drift timer reports the difference.
- [The trailer names a person who left] D5 falls through to every
  approver, so the item still reaches someone who may decide it.
- [The wrapper parses a remote request] `SSH_ORIGINAL_COMMAND` is the
  forced command's attack surface. The wrapper never hands it to a
  shell and accepts one fixed first word and a listed tenant name.

## Migration Plan

The loop's reader and records first: with no `persons` key nothing
changes. Then the host's converge renders the files for one tenant, and
each person switches their chat's MCP entry to the wrapper. Rollback is
removing the tenant's `loop:` block and the profile key.

## Enforcement

The wrapper and the loop each refuse an unlisted person; the loop
refuses a driver's person-only act in the same function that refuses
`--by orchestrator` on a person's item (`coding-loop/FR-54/S3`). A test
per scenario runs the loop over a fixture repository with a scripted
CLI; the sudoers rendering is checked by `visudo -cf` in the host
package's render test, the forced command and the shell grant by
`deployment/FR-244/S5` and `S6`, and the two-account path by an
attended run on a Linux host (task 3.2).

## Open Questions

None. The key restriction is decided above.

## Amendment 2026-11-18 (rules and gates review)

### Grounding

Checked on this tree at `56e74905a`:

- `packages/gatehouse/lib/gatehouse/actor.ex:15-21`: `parse("agent")`,
  `parse("runner")`, anything else, unset included, is `:person`.
- `actor-env.sh:3-8` prefixes `export GATEHOUSE_ACTOR=agent; ` only for a
  subagent's command; `precommit.sh:100` forces `agent` only for the
  `readonly` and `test_integrity` steps. The main session is a person to
  every other step and to `mix gatehouse.openspec.approve`.
- `packages/gatehouse/lib/gatehouse/events/context.ex:64` already reads
  `CLAUDECODE=1` as `orchestrator` for event records; the actor checks
  do not.
- `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:219` starts a
  coder with `GATEHOUSE_ACTOR=agent`, `GATEHOUSE_LOOP=1` and `CLAUDECODE`
  removed; `git.ex:9` runs the loop's git as `runner`.
- `packages/lagrange_loop/lib/lagrange/loop/priority.ex:30` refuses
  `agent` and `runner`: "only a person or the orchestrator's chat sets a
  priority". Binding a chat as plain `agent` would break it, hence the
  `orchestrator` actor.
- `Gatehouse.Base`: `GATEHOUSE_BASE` (`base.ex:27-47`) moves every diff
  check's base, so `GATEHOUSE_BASE=HEAD git commit` empties `readonly`,
  `task_ledger` and `test_integrity`; `GATEHOUSE_MIRROR_AHEAD_OK` is read
  by `System.get_env` (`base.ex:204`); `person_commit/3`
  (`base.ex:411-445`) is three trailers ("Trailers are all the proof
  there is").
- `lagrange_loop/lib/lagrange/loop/orchestrator.ex:23` takes the person
  from `LAGRANGE_PERSON`, then `USER`, then `LOGNAME`.
- `Gatehouse.OpenSpec.Approve.allowed/2` (`approve.ex:128-139`) refuses
  `agent` and lets any other actor approve `--by person`.
- `lagrange-lane-protocol/SKILL.md:90-93` tells an agent that a commit
  editing a read-only path "carries `Approved-By: person` or
  `Approved-By: orchestrator`" (F5), while `:51-52` of the same file
  allows only `Test-Rewrite:` and `Co-Authored-By:`.

### D9. Four actors, bound by whoever starts the process

`Gatehouse.Actor` knows `agent`, `orchestrator`, `runner` and `person`
(`verification/FR-1312`). `orchestrator` is an agent for every diff
check, guard and settings reader; only the loop's own order and inbox
commands (priority, `--by orchestrator` answers) tell it from `agent`.
The binder, not the caller, sets the value:

- the plugin's `SessionStart` writes `export GATEHOUSE_ACTOR=...` to
  `CLAUDE_ENV_FILE` for every Claude session: `orchestrator` when the
  hook input has no `agent_id` and no actor is set, else keeps a set
  `agent` or `runner`; `actor-env.sh` still forces `agent` on a
  subagent's command;
- the loop sets `agent` on each coder turn and `runner` on its own git;
- outside every harness the actor is unset, and only there is it
  `person`.

`parse/1` loses its catch-all `:person`. Unset reads `CLAUDECODE` and
`GATEHOUSE_LOOP`: either set means an agent. The shell guard of
`guard-an-agents-writes-from-the-readonly-setting` (`verification/FR-1229`)
refuses an agent's `export GATEHOUSE_ACTOR=person`.

Alternative: a signed token in the environment (rejected: an agent
reads its own environment, so a token proves nothing the binder does
not). Alternative: plain `agent` for the main session (rejected by
`priority.ex:30`, and the event record already says `orchestrator`).

### D10. Marked variables go through one reader

`declare-gatehouse-settings-in-one-schema` owns the table that marks a
variable as one an agent may not set; this change refuses them. Every
read of a marked variable goes through `Gatehouse.Config.env/1`
(`verification/FR-1313`), which stops the command for an agent,
orchestrator or runner actor that has it set, naming the setting that
replaces it. `Gatehouse.Base`'s direct reads move onto it, and a source
check (`mix gatehouse.rules` of `declare-every-rule-in-one-registry`, or
a test until then) fails on a `System.get_env` of a marked name. A run's
`--base REF` is the same hole by a flag and is refused for those actors
unless it names the ref `base:` resolves to. `mix gatehouse.brief`
prints the actor, its binder and the marked variables.

Alternative: ignore the variable silently for agents (rejected: an
agent then believes a base it set is in force).

### D11. A person commit is a signature

A person commit (`verification/FR-1314`, `verification/FR-1302`
modified) is one whose signature `git verify-commit` accepts with
`gpg.ssh.allowedSignersFile` set to the file `person_signers:` names;
the principal is the person. The trailers stay as a record, not as
proof. The signers file is guarded as the list's own file is (D9 of
`guard-an-agents-writes-from-the-readonly-setting`), so an agent cannot
add its own key. `Gatehouse.Base.person_commit/3` keeps its signature
and caller, and the authorship predicate (`verification/FR-1310`) calls
it.

An approval commit is trusted by shape plus actor:
`Approved-By: person` needs a person commit; `Approved-By: orchestrator`
needs the approval rules to let an orchestrator approve each change it
names, re-judged by the step from the change's metadata.
`mix gatehouse.openspec.approve --by person` refuses any actor but
`person`.

Alternative: record the actor in a trailer (rejected: text, the defect
itself). Alternative: a server-side receive hook as the only judge
(rejected: a product without the server mirror gets nothing; it may be
added later on top).

### D12. The lane skill stops teaching trailers

`lagrange-lane-protocol/SKILL.md:90-93` is replaced by one line: a lane
never edits a read-only path; an approved contract or an SCR comes from
`mix gatehouse.openspec.approve` run by its actor.
`declare-every-rule-in-one-registry` later generates that line from the
approval rule's entry.

### Enforcement (amendment)

- D9: `actor_test.exs` for `parse` and the harness default;
  `claude_plugin_session_start_test.exs` for the file `SessionStart`
  writes; the loop's coder env test for the turn's binding.
- D10: `config_env_test.exs` runs a gate with each marked name set per
  actor; a test greps `packages/*/lib` for `System.get_env` of a marked
  name and fails on one.
- D11: `person_commit_signature_test.exs` signs fixture commits with an
  SSH key made in the test; `approve_actor_test.exs`.
- D12: `skills_test.exs` fails when a shipped skill names
  `Approved-By:` as something an agent writes.

### Forward review (amendment)

#### Related changes

- `declare-gatehouse-settings-in-one-schema`: the marked variables and
  `person_signers:`; depended on.
- `declare-every-rule-in-one-registry`: the approval rule's actor scope
  and the generated skill line; depended on.
- `guard-an-agents-writes-from-the-readonly-setting`: the shell refusal
  and the authorship predicate; depended on.
- `run-every-agent-guard-from-one-hook-entry`: later folds
  `actor-env.sh` into its dispatcher; it keeps D9's values.
- `schedule-coder-turns-across-credentials`: separates the coder's Unix
  account, which the open question below needs.

#### Options

One-way door: every product's approvals and test rewrites become
signature-gated. Criteria in order: an agent cannot pose as a person, a
person's flow stays one command, no new service.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Harness binding plus signed person commits (chosen) | a key per person | one signers line per person | a person without a key cannot approve | about 350 |
| Harness binding, trailers kept | small | none | any process types the trailers | about 200 |
| Server receive hook only | a hook per mirror | one per host | no check off the mirror | about 300 |

Switch if: a product cannot give its persons signing keys; it then
keeps `--by orchestrator` within the approval rules and leaves
person-only changes to a host whose receive hook signs.

#### Load and time budget

`SessionStart` writes one more line. `git verify-commit` runs once per
candidate person commit per step, milliseconds each.

#### Complexity

O(commits in range) signature checks, only for commits that touch a
judged path.

#### Resource bounds

No new process lives past its command; the signers file is read per
check.

#### Recursion and re-entry

None: binding happens once per session start or process start.

#### Failure and degraded mode

No signers file, or git without SSH signing: no commit is a person
commit, so a person's rewrite measures from the base and an agent is
blocked; the person approves in a terminal once the key is listed. An
unknown actor value is an agent, so every failure closes.

#### Security and tenancy

The trust boundary moves from text to the binder and the signing key.
An agent can still run `env -u GATEHOUSE_ACTOR`; the shell guard refuses
it, and unset inside a harness is an agent anyway.

#### Public interface

`GATEHOUSE_ACTOR=orchestrator` (new value); `person_signers:` (key,
declared by the schema change); `mix gatehouse.brief` prints the actor.

#### Observability

Each refusal names the actor and its binder; the brief shows both.

#### Second and third step

`run-every-agent-guard-from-one-hook-entry` folds `actor-env.sh` into
its dispatcher. A host receive hook may later check the same signature
on push.

### Open question (amendment)

A loop approval for a person through the wrapper (`coding-loop/FR-181/S2`)
runs as the tenant's service account, which holds no person's key.
Options: (a) the person signs locally and pushes the approval commit,
the loop only checks it; (b) the wrapper signs with a tenant approval key
held by a separate account that only the wrapper's sudoers line reaches;
(c) such approvals stay `--by orchestrator`. Pick: (a) now, since it
needs no new key handling and the signature then is the person's own;
(b) once `schedule-coder-turns-across-credentials` moves coder turns off
the service account.
