## ADDED Requirements

### Requirement: `deployment/FR-467` - every mirror declares its forward, and the converge refuses one that does not

Each `lagrange_loop_repos` row SHALL declare `forward:` as a URL, or as
`{never: REASON}` with a reason that is not empty. When the rows are
generated from the estate (`deployment/FR-459`), a repository's
`forward: [to: :public]` SHALL give the row `forward:` its `public` URL,
and its `forward: [never: REASON]` SHALL give the row `forward: {never:
REASON}`; an estate repository with a `host` and no `forward` SHALL be
refused by `mix lagrange.host.playbook`, naming the repository and the
estate file. The loop rows check SHALL refuse, before any command and
naming the row, a row with no `forward:`, a `never` with an empty or
missing reason, a `forward:` of any other shape, and a forward URL holding
a password, with a message that names both accepted forms and never the
URL's password. A converge that passes the check SHALL print one line per
row: `mirror NAME: forwards to URL`, or `mirror NAME: no forward (never:
REASON)`. A row with `{never: REASON}` SHALL get no forward, as a row
without `forward:` does under `deployment/FR-303`.

#### Scenario: an undeclared mirror is refused before anything runs {#deployment/FR-467/S1}
- **GIVEN** a loop declaration with two rows, one with `forward:` a URL and one with no `forward:`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it exits non-zero naming the second row, `forward:` and `never`, and no `ansible-playbook` command runs

#### Scenario: a never without a reason is refused {#deployment/FR-467/S2}
- **GIVEN** a row with `forward: {never: ""}`, another with `forward: {never: nil}`, and another with `forward: 42`
- **WHEN** the loop rows check runs on each
- **THEN** each is refused naming its row, and a row with `forward: {never: "a person pushes each release"}` passes

#### Scenario: an estate repository without a forward is refused {#deployment/FR-467/S4}
- **GIVEN** a host repository whose estate declares `kit` with `forward: [to: :public]` and a `public` URL, `shop` with `forward: [never: "a person pushes"]`, and `lib` on the same host with no `forward`
- **WHEN** `mix lagrange.host.playbook` runs, then runs again after `lib` gets `forward: [never: "a library pushed by hand"]`
- **THEN** the first run exits non-zero naming `lib` and `ops/platform.exs` and writes no file; the second writes a `kit` row whose `forward:` is the public URL and `shop` and `lib` rows with `forward: {never: REASON}`

#### Scenario: the converge names each mirror's forward {#deployment/FR-467/S3}
- **GIVEN** a row forwarding to a local bare repository from a mirror with no `green`, and a row declaring `never` with the reason `a person pushes each release`
- **WHEN** the loop play converges, and `main` is pushed to both mirrors
- **THEN** the output names the first mirror with the URL and the second with `no forward (never: a person pushes each release)`, the first target receives `main` by `deployment/FR-303`, and the second mirror forwards nothing

### Requirement: `deployment/FR-468` - the converge removes only a hook it wrote, and the forward records what it sent

The `post-receive` hook the `loop_host` role writes SHALL carry, in its
first two lines, a mark naming the role and the requirement. For a row
that neither forwards nor is marked canary, the converge SHALL remove the
mirror's `post-receive` only when the file carries that mark, and SHALL
print `mirror NAME: post-receive removed (never: REASON)`; a hook without
the mark SHALL be left as it is, and the converge SHALL print a warning
naming the file and the row. The forward's key SHALL be read from the
mirror owner's `~/.ssh/lagrange_forward-NAME` for the row NAME, one key
per repository, and a row SHALL name no key path. Each forward SHALL write, beside `forward.log`, the file
`forward.state` by a rename, holding one line per ref the push or the
proof moved, `REF<TAB>SHA<TAB>RESULT<TAB>TIME`, where RESULT is `ok`,
`failed`, `held` (`main` held behind `green` by `deployment/FR-443`) or
`skipped: no key at PATH`, so a reader learns the last result for `main`
without parsing the log. The hook SHALL still exit 0 whatever the forward
returns.

#### Scenario: a foreign hook is kept and named {#deployment/FR-468/S1}
- **GIVEN** a mirror whose row declares `never` and whose `post-receive` holds a script without the role's mark
- **WHEN** the loop play converges
- **THEN** the script is unchanged, and the output warns naming its path and the row

#### Scenario: a marked hook of a row that stops forwarding is removed and said {#deployment/FR-468/S2}
- **GIVEN** a converged row that forwarded to a local bare repository, whose declaration then changes to `never` with a reason
- **WHEN** the loop play converges again
- **THEN** the mirror has no `post-receive`, and the output names the row, `post-receive removed` and the reason

#### Scenario: the forward records each ref's result {#deployment/FR-468/S3}
- **GIVEN** a converged row forwarding to a local bare repository, with the key file present at `lagrange_forward-NAME` and a mirror with no `green`
- **WHEN** `main` and a branch are pushed, then the forward target is made to refuse and `main` is pushed again
- **THEN** after the first push `forward.state` names `refs/heads/main` and the branch with `ok`, and after the second it names `refs/heads/main` with `failed`

#### Scenario: a missing key is recorded, not an error {#deployment/FR-468/S4}
- **GIVEN** a converged row forwarding to a local bare repository and no file at `lagrange_forward-NAME`
- **WHEN** `main` is pushed
- **THEN** the push succeeds, the target is unchanged, and `forward.state` names `refs/heads/main` with `skipped: no key at` the path

### Requirement: `deployment/FR-469` - connect drops the stand-in push URL once the forward is live

`mix lagrange.platform connect [--repo R]` SHALL, for a repository whose
estate forward is `to:`, read the mirror's `forward.state` over SSH the
way the host report of `deployment/FR-461` is read, and when its
`refs/heads/main` line is `ok` and names the mirror's `green` (or its
`main` when the mirror has no `green`), SHALL replace the push URLs of the
checkout's public remote, the stand-in pair of the public URL and the
mirror URL, with one push URL that no transport serves and whose text
names the mirror remote (`DISABLED-push-to-MIRROR_REMOTE`), so that a
push to the public remote fails naming where to push and the mirror stays
the only push target (`deployment/FR-303`). This is the one change to a remote other than the
mirror remote that `connect` makes beside `deployment/FR-465`. It SHALL
print each change and change nothing else.
While the forward is not live it SHALL keep the push URLs and print the
reason it read (no state, a `failed`, `held` or `skipped` line, or a
`main` the state does not name). For a repository whose estate forward is
`never`, it SHALL leave the public remote's push URLs as they are. A
second run SHALL change nothing.

#### Scenario: a live forward drops the stand-in {#deployment/FR-469/S1}
- **GIVEN** a checkout whose public remote has two push URLs, a bare public repository and the bare mirror, an estate declaring `forward: [to: :public]`, a stub `ssh` that serves the mirror's files from a temporary directory, and a mirror whose `forward.state` names its `green` commit on `refs/heads/main` with `ok`
- **WHEN** `mix lagrange.platform connect` runs, and runs again
- **THEN** the public remote has no push URL naming the mirror, `git push` to the public remote exits non-zero naming the mirror's remote, the output names the removed URL, and the second run prints and changes nothing

#### Scenario: a forward not yet live keeps the stand-in {#deployment/FR-469/S2}
- **GIVEN** the checkout of S1, once with no `forward.state`, once with `refs/heads/main` `skipped: no key at` a path, and once with a state naming an older commit than the mirror's `green`
- **WHEN** `mix lagrange.platform connect` runs in each case
- **THEN** both push URLs remain, and the output names the reason it read

#### Scenario: a never repository is left alone {#deployment/FR-469/S3}
- **GIVEN** a checkout whose estate declares the forward `never`, with a public remote holding one push URL
- **WHEN** `mix lagrange.platform connect` runs
- **THEN** the public remote's push URLs are unchanged
