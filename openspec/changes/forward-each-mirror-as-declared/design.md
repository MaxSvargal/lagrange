## Context

What exists on Lagrange `main` 73c149197:

- `deployment/FR-303` (approved in `stabilize-the-loop-and-main-gate`,
  built): a row with `forward: URL` gets a `post-receive` hook that pushes
  every updated head and tag to the URL in the background, as the mirror
  owner, logs to `forward.log` and exits 0. A row without `forward:` gets
  no forward. The play installs no credential.
- `deployment/FR-443` (approved in `land-green-lanes-in-host-trains`, with
  SCR-002 accepted on a lane): `main` is forwarded only at `green`, other
  refs at once; a mirror without `green` forwards `main`. `lagrange-green`
  runs the same forward after it moves `green`.
- `deployment/FR-247` and `deployment/FR-302`: the loop rows and the
  `git_insteadof` rewrite of a public URL to its mirror.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml:128-171` of the `loop_host` role: the hook is
  templated for rows with `forward` or a true `canary` and deleted, with
  `state: absent`, from every other row. A deletion shows as `changed` in
  the Ansible output and nowhere else. The key path is
  `item.forward_key | default(~owner/.ssh/lagrange_forward)`.
- `LagrangeHost.LoopRows.rows/3` refuses any row key matching
  `~r/pass|token|secret|key|credential|auth|cookie|session/i`, so
  `forward_key` can never pass, and every row shares the one default path.
- The estate draft (`declare-the-estate-and-check-every-connection`)
  declares `forward: [to: :public, key: PATH]` or `[never: REASON]` per
  repository (`deployment/FR-491`), generates the loop rows from it
  (`deployment/FR-459`), reports `forward:REPO` (`deployment/FR-463`,
  `warn undeclared` for a repository with no `forward`), and defines
  `mix lagrange.platform connect` as touching only the mirror remote
  (`deployment/FR-465`).

## Measurements

Read on 2026-11-20 (analysis failure 2, and `git remote -v` in a Lagrange
checkout on the workstation):

| Fact | Value |
|---|---|
| Rows declaring `forward:` on the dev server | 0 |
| Mirrors with a `post-receive` hook or `forward.log` | 0 |
| Push URLs on Lagrange's `origin` | 2: the public repository and the mirror |
| RESHER public behind its mirror | 667 commits |

No timing is claimed.

## Decisions

### D1. The declaration lives in the row, and its absence is refused

A row's `forward:` is a URL or `{never: REASON}` (`deployment/FR-467`).
The check sits in `LagrangeHost.LoopRows`, which already refuses bad rows
before any command, so a hand-written row and a generated one meet the
same rule. The estate's forms map one to one; the generator refuses an
estate repository on a host with no `forward`, so the playbook never
writes a row the check would refuse.

The role keeps treating a row with no `forward:` as "no forward", so
`deployment/FR-303/S3` stays true at the role level; the refusal is one
layer up.

Rejected:

- A warning instead of a refusal. A warning is what the converge already
  gives for the deletion (a `changed` line), and nobody read it for weeks.
- A default of `never` when absent. It is today's behaviour, the one that
  hid failure 2.
- Requiring a reason for a URL too. The URL is the reason.

### D2. The role removes only what it wrote, and says so

The hook gets a mark in its first two lines naming the role and
`deployment/FR-468`. Removal for a non-forwarding, non-canary row is
guarded by the mark and printed with the row's `never` reason. A hook
without the mark is a person's or another tool's, and the converge leaves
it and warns. The role keeps a like rule for AppArmor profiles, where only a file no
package owns is removed (`apparmor_foreign_test.exs`, `deployment/FR-247/S1`).

Rejected: removing any `post-receive`. That is the silent deletion of
failure 2, and it would delete a hand-written canary or an experiment.

### D3. One key per repository, at a path no row names

The key is `~MIRROR_OWNER/.ssh/lagrange_forward-NAME`. A GitHub deploy
key opens one repository, so one key per forwarded repository is the
least access. Fixing the path by the row's name means no row names a
key, and `LoopRows`' credential guard stays as it is.

Rejected:

- A `forward_key` row key. It needs the guard loosened, which only the
  owner may approve, and a path is not the secret anyway.
- One machine-user key for every repository. It works, but gives a
  forward of one repository write access to every repository of that
  user.
- A key path under a name the guard does not match (`forward_identity`).
  It passes the guard by spelling, not by reason.

The estate's `forward: [to: :public, key: PATH]` holds a `key:` this
design does not read (Open Question 1).

### D4. A state file a reader can trust, beside the log

`forward.log` is a log: appended in the background, partly from a
subshell, read last-line-first. A check or `connect` that must decide
"is the forward live" needs the last result per ref, so each forward also
writes `forward.state` by a rename, one line per ref it handled:
`REF<TAB>SHA<TAB>RESULT<TAB>TIME`. `held` is the `deployment/FR-443` case;
`skipped: no key at PATH` is the missing key. The estate's `forward:` row
(`deployment/FR-463`) can read it in place of comparing heads and the last
log line; that change decides.

Rejected: comparing the mirror's `main` with the public `main`. While the
Mac's stand-in push URL exists, both move together whether the forward
works or not, so equality proves nothing about the forward.

### D5. `connect` retires the stand-in only after the forward proved itself

`connect` (`deployment/FR-465`) reads `forward.state` over the SSH it
already uses and, when `refs/heads/main` is `ok` at the mirror's `green`
(or `main` without `green`), replaces the public remote's push URLs with
one, `DISABLED-push-to-MIRROR_REMOTE`, that git cannot reach. A push to
`origin` then fails with a message naming the URL text, which names the
remote to push to. `deployment/FR-303` already says the mirror is the
only push target; this makes a mistaken push fail at once rather than go
around the gate.

This widens `deployment/FR-465`'s "changes no remote but the mirror
remote" by one case. Both are drafts; the estate change can name FR-469
as the exception, or this change modifies FR-465 once it is approved.

Rejected:

- Removing only the mirror push URL. `git push origin` would then push
  straight to the public repository, around the mirror and the gate.
- `--push` URL equal to the mirror URL. It keeps the stand-in's shape and
  pushes to the mirror through a remote whose fetch URL is elsewhere,
  which is the kind of split wiring the estate change removes.
- Removing the stand-in before the forward is live. A push between the
  two would reach the mirror and never the public repository.

### D6. The key is a person step

The play installs no credential (`deployment/FR-303`), and handling
credentials is not granted to agents. Task 5.1 is a `{person:}` task with
the exact commands; nothing in it is run by an agent.

## Prior Art

- `deployment/FR-303`, `deployment/FR-443`: the forward and its hold,
  reused unchanged.
- GitHub deploy keys: one key per repository, write access optional; D3
  follows their scope.
- The role's handling of AppArmor profiles, which removes only a file no
  package owns: D2 follows it.

## Reuse Record

- `LagrangeHost.LoopRows.check/5` and its refusal style: extended, not
  copied.
- `templates/post-receive.j2`: extended with the mark and the state file.
- The host script of `deployment/FR-461` (one SSH call): reused by
  `connect` to read `forward.state`.
- Searched and not reused: `LagrangeHost.LoopProbe` (reads services and
  tools, not mirror files).

## Enforcement

- `test/loop_rows_forward_test.exs` (lagrange_host) grades FR-467/S1, S2
  and S4 with an inventory in a temporary directory and a stub
  `ansible-playbook` that records whether it ran.
- `test/loop_host_mirrors_forward_test.exs` (lagrange_host,
  `@moduletag :local_play`) grades FR-467/S3 and FR-468 with bare
  repositories in a temporary directory, as
  `loop_host_mirrors_test.exs` does for FR-303.
- `test/platform_connect_forward_test.exs` grades FR-469 with a fixture
  checkout, bare public and mirror repositories, and the stub `ssh` of
  `deployment/FR-462/S1`.

## Risks

- Every converge on the dev server and on the second host fails until
  each row declares `forward:`. That is the point; the message names the
  row and both forms, and `never` with a reason keeps today's behaviour.
  Task 4.1 asks the orchestrator to declare the rows before this lands.
- A renamed key path breaks a forward that used the shared default. No
  row forwards today (Measurements), so nothing breaks now.
- A `DISABLED-…` push URL surprises a person who pushes to `origin` by
  habit. The failure names the mirror remote; the escape hatch is one
  `git remote set-url --push`.

## Open Questions

1. The estate's `forward: [to: :public, key: PATH]` names a key path that
   D3 does not read. Options: (a) the estate change drops `key:`, and the
   path is always `~MIRROR_OWNER/.ssh/lagrange_forward-NAME`; (b) the
   generator passes `key:` into the row under a name the credential guard
   allows; (c) the guard exempts `forward_key`. Recommended: (a). Nothing
   needs a second path, (b) passes the guard by spelling, and (c)
   loosens a guard, which is the owner's call.
2. Should `connect` set the disabled push URL (D5), or only remove the
   mirror's? Recommended: the disabled URL, because `deployment/FR-303`
   makes the mirror the only push target and a push around it skips the
   gate. If the owner wants `git push origin` to keep working for the
   public repository, remove only the mirror's URL.
3. Should RESHER's `never` later become `[to: :public]` with `main` held
   at `green`, once the owner trusts the gate? Recommended: not in this
   change; RESHER's own rules ask for a person per push.
