# model-access

Capability directory for the `Axonn.ModelAccess` domain.

## Purpose

`Axonn.ModelAccess` answers two questions: **how the platform reaches a model provider,
and on whose credential.**

Most of it is not a resource. One resource
(`Axonn.ModelAccess.Credential`) covers the part that needs durable, queryable,
policy-guarded storage. Everything else is behaviour over external processes and HTTP —
two backends and three domain-module functions that introspection cannot see at all.

## Non-Goals

- **Metering and attribution.** What a call cost and who is billed is `Axonn.Metering`'s.
  This domain answers *who funds it*; it does not write a consumption record.
- **Run durability and provenance.** Which model produced what, on which run, is run
  state — `007-agent-runtime` owns it.
- **Sandbox execution.** The delegated CLI runs as a supervised OS process; confinement,
  placement and teardown of sandboxes belong to `Axonn.Sandbox`.
- **The prompt itself.** Composing a request is `ash_ai`'s job. `DirectApi` is a seam that
  contributes attribution and credential resolution, and otherwise leaves the action alone.

## Requirements

Two ID namespaces appear below.

A `015-` prefix means `specs/015-model-access/spec.md` stated that requirement and this
file carries it forward unchanged. A `model-access/` prefix means the requirement has **no
Spec Kit predecessor**.

Residue only. Anything the DSL declares — the credential's attributes, its
`unique_tenant_provider` identity, the `status == :active` filter on `funding_for`, the
tenant-scoping policy — lives in the derived contract (`contract.md`) and is not restated here.

### Requirement: `015-FR-005` — a credential value has nowhere to travel

No caller outside this domain SHALL obtain a credential's secret.

The three public domain-module functions each **project the one field they need out of the
record and discard the rest**; the record itself is never returned and never inspected
whole. This is a stronger guarantee than "callers should not read it", and it is why
`credential_problem/2` returns a purpose-built struct carrying three facts — provider,
status, and a sentence — rather than the credential.

`CredentialProblem` carries no secret **and no credential id**, because it crosses into
operator-facing messages, which is precisely the surface this requirement exists to keep a
credential value off.

#### Scenario: no public function returns a credential record {#model-access/015-FR-005/S1}

- **WHEN** any of the three `Lagrange.ModelAccess` domain-module functions is called
- **THEN** the returned value contains no secret, no encrypted secret, and no credential id
- **AND** the credential record is not returned and not inspected whole

### Requirement: `015-FR-024` — the funder is answered, or not answered

`credential_funding_source/2` MUST return `{:ok, :platform | :tenant}` or `:error`.

A caller MUST NOT read `:error` as `:platform`. An unestablished funder becomes an
accounting gap, never a defaulted row — the same rule `Lagrange.Metering` states for
its own writes.

#### Scenario: an unestablished funder is an error, not a default {#model-access/015-FR-024/S1}

- **WHEN** `credential_funding_source/2` is called for a pair with no active credential
- **THEN** it returns `:error`
- **AND** the caller records an accounting gap rather than writing a row funded `:platform`

### Requirement: `015-FR-003` — unavailability is reported before capacity is consumed

A backend that cannot be used MUST be reported by name **before** a run consumes execution
capacity. It therefore cannot be an execution error: by the time an action raises, the
capacity is already spent.

`Backend.available/1` and `Backend.unavailable/3` return an `Availability` struct whose
`reason` is `nil` exactly when `available?` is true, mirroring `ExSandbox.Capability`'s
`{name, available?, detail}` shape rather than inventing a second idiom for the same job.

A launch that has **no credential to authenticate from** MUST be reported here, as an
`Availability` with reason `:unauthenticated` — not as a `Refusal` and not as a run failure.
Both halves are load-bearing: a refusal is retriable by construction, and retrying a launch
with no credential can never succeed; a run failure arrives after capacity has already been
spent. A tenant credential that is revoked or expired is not by itself that case: it funds
nothing, and the launch goes on the platform's credential (`model-access/FR-039`), so it is
unavailability only when the platform holds none either.

A delegated CLI that cannot authenticate MUST be reported here the same way, as an
`Availability` with reason `:unauthenticated`, before execution capacity is consumed.

#### Scenario: a revoked credential is unavailability, not refusal or failure {#model-access/015-FR-003/S1}

- **WHEN** a run is started for a tenant whose only credential at a provider is revoked or
  expired, or that has none, while the platform holds no credential either
- **THEN** an `Availability` with `available?: false` and reason `:unauthenticated` is
  returned before execution capacity is consumed
- **AND** it is not a `Refusal`, so nothing marks it retriable
- **AND** it is not reported as a run failure

#### Scenario: an unauthenticated harness is unavailability, not refusal or failure {#model-access/015-FR-003/S2}

- **WHEN** a run is started while the delegated CLI cannot authenticate
- **THEN** an `Availability` with `available?: false` and reason `:unauthenticated` is
  returned before execution capacity is consumed
- **AND** it is not a `Refusal`, so nothing marks it retriable
- **AND** it is not reported as a run failure

### Requirement: `015-FR-001`, `015-FR-002` — named backends, never interchangeable

Every model interaction MUST run through a **named** backend, and the kinds MUST
NOT be presented as interchangeable at the points where they differ.

The system SHALL declare two agent backend kinds, `:delegated_cli` and `:api`,
and for each kind which platform guarantees it provides and where its loop
runs. `guarantee/2` SHALL be total over `kinds/0` × `guarantees/0`. A
generation provider and the application gateway SHALL be declared in the same
table, as rows of their own, so that every way a request leaves the platform
for a model provider has a declared guarantee level.

Where a guarantee level was recorded against a kind that was later removed,
and the kind returns, the system SHALL compare the returning kind's declared
levels with the recorded ones, and a returning level below the recorded one
SHALL fail a test.

#### Scenario: every interaction records the backend that executed it {#model-access/015-FR-001/S1}

- **WHEN** a model interaction completes through either backend kind
- **THEN** the recorded interaction names which backend executed it

#### Scenario: the ledger answers for every kind it declares {#model-access/015-FR-002/S1}

- **WHEN** `guarantee/2` is called for every pair in `kinds/0` × `guarantees/0`
- **THEN** every pair returns a level
- **AND** an unprovided guarantee returns `:not_provided` rather than nil
- **AND** every level carries a stated reason, not a bare level
- **AND** the assertion fails rather than passes vacuously if either vocabulary
  is empty

#### Scenario: dropping a kind does not shorten the record of what it cost {#model-access/015-FR-002/S2}

- **GIVEN** the four levels recorded when `:direct_api` was removed
- **WHEN** `:api` declares its guarantees
- **THEN** each of the four is `:provided` for `:api`
- **AND** an edit lowering one of them fails a test

### Requirement: `015-FR-014` — an unprovided guarantee is an explicit property

A guarantee a backend does not provide MUST be recorded as `:not_provided`, rather than
left absent.

`Backend.guarantee/2` is **total over `kinds/0` × `guarantees/0`**, so there is no way to
omit a guarantee. The table is data rather than prose for exactly this reason: a table in
a moduledoc cannot be read at runtime and written onto a run, so the absence it describes
would be as invisible as this requirement forbids. *(This file does not restate the table
— `Lagrange.ModelAccess.Backend` holds it.)*

#### Scenario: guarantee/2 is total over kinds and guarantees {#model-access/015-FR-014/S1}

- **WHEN** `guarantee/2` is called for every pair in `kinds/0` x `guarantees/0`
- **THEN** every pair returns a value
- **AND** an unprovided guarantee returns `:not_provided` rather than raising or returning nil

### Requirement: `model-access/FR-001` — outcomes map onto the existing closed set

`Backend.map_outcome/1` MUST map execution outcomes onto the failure reasons the operation
record already enforces, and MUST NOT extend that set.

The set is an Ash `one_of` constraint enforced by the data layer at write time.
`backend_test.exs` reads it **from the resource** rather than restating it, because a list
copied into a test keeps passing after the resource's list changes — and the write then
fails in production instead.

#### Scenario: an unmappable outcome does not widen the set {#model-access/FR-001/S1}

- **WHEN** `map_outcome/1` is given an execution outcome
- **THEN** the result is a member of the operation record's declared `one_of` set
- **AND** the test reads that set from the resource rather than restating it

### Requirement: `015-FR-010`, `015-FR-016`, `model-access/FR-002` — the delegated CLI owns its own buffer

The delegated-CLI backend MUST run as a supervised external process (`015-FR-010`) and MUST
capture its progress as run state as it arrives (`015-FR-016`), which together require a
streaming, cancellable invocation rather than a synchronous one.

`model-access/FR-002`: it MUST NOT lose or corrupt bytes from the event stream it observes.

`MuonTrap.Daemon` is the obvious implementation and MUST NOT be used. MEASURED: its
256-byte inter-chunk buffer means a line split across two reads loses bytes from its
middle — 500 + 500 bytes forming one line emit **756**.

The alternatives do not exist: `:into` is `MuonTrap.cmd/3`-only, `cmd/3` is synchronous so
it can neither stream nor be cancelled, and `:logger_fun` runs after the splitter and
cannot recover what was already dropped.

#### Scenario: a line split across two reads survives intact {#model-access/FR-002/S1}

- **WHEN** the child emits a single line whose bytes span more than one pipe read, longer
  than 256 bytes
- **THEN** the observed line equals the emitted line exactly
- **AND** the assertion covers the split point as a property, not one chosen offset, because
  the corruption depends on where the OS split the read

### Requirement: `015-FR-011` — what the bypass keeps, and what it cannot

Opening the muontrap wrapper directly MUST NOT give up orphan prevention. It does not:
that lives in the **C wrapper**, not the GenServer — stdin EOF, then SIGTERM → 500 ms →
SIGKILL. MEASURED through this exact bypass: closing the port on a running child reaps it.

⚠️ **Descendant reaping requires cgroups, and macOS has none.** MEASURED on macOS: the
immediate child is always reaped, but `sh -c "A & B"` leaks **both**. This is a stated
limit of the host, not a defect to be fixed here, and anything relying on descendant
cleanup MUST NOT assume it on macOS.

#### Scenario: closing the port reaps the immediate child {#model-access/015-FR-011/S1}

- **WHEN** a delegated backend's run is cancelled while its child is running
- **THEN** the child process is gone after the port closes

#### Scenario: descendant leakage on macOS is asserted, not assumed away {#model-access/015-FR-011/S2}

- **WHEN** the child is `sh -c "A & B"` on a host without cgroups
- **THEN** the test records that descendants survive
- **AND** no code path treats descendant cleanup as guaranteed on such a host

### Requirement: `model-access/FR-003` — consumption is observed, never wrapped

Model consumption MUST be measured by telemetry, never by inspecting a return value.

Wrapping cannot work: `ash_ai` discards usage before returning, and one prompt action makes
**N+1 model calls** across two code paths — N tool-loop iterations plus one
`generate_object/4`.

Attribution MUST ride inside the `telemetry:` option rather than as free-standing request
options. MEASURED: `req_llm` reads request options through a fixed 17-key allowlist and
**silently ignores everything else**, so a free-standing key would be dropped without error.

#### Scenario: usage is captured across every model call {#model-access/FR-003/S1}

- **WHEN** one prompt action makes N tool-loop iterations plus one `generate_object/4`
- **THEN** consumption is observed for the calls via telemetry
- **AND** no code path derives consumption from the action's return value

#### Scenario: attribution rides inside the telemetry option {#model-access/FR-003/S2}

- **WHEN** attribution is injected for a request
- **THEN** it is packed under the `telemetry:` option
- **AND** a test asserts it arrives at the provider boundary, since a free-standing option
  key would be dropped silently by the fixed allowlist

### Requirement: `model-access/FR-004` — placement is public schema, held by a test

`Credential` SHALL declare no multitenancy strategy, and that is the requirement rather than an
oversight.

Tenancy is schema-per-tenant and offboarding runs `DROP SCHEMA … CASCADE`, which would
delete the record of a tenant-supplied credential while the credential itself keeps working
at the provider. Because these rows are not
schema-isolated, the resource's policies are load-bearing rather than defensive.

This is not an exception carved out for one resource: **no resource in this codebase
declares a multitenancy strategy**, each for a recorded reason of its own.

`test/axonn/model_access/credential_placement_test.exs` holds the decision in place,
because nothing else would fail if it were reversed — a tenant offboarded with no
credentials passes either way, and one offboarded with credentials loses them silently,
since `CASCADE` reports success.

#### Scenario: offboarding a tenant does not delete its credential rows {#model-access/FR-004/S1}

- **WHEN** a tenant holding a registered credential is offboarded and its schema is dropped
- **THEN** the credential row still exists
- **AND** the test is written for a tenant that HAS credentials, because one without them
  passes whether or not the decision was reversed

### Requirement: `model-access/FR-005` — attribution is stored, never traversed

`tenant_ref` SHALL be an opaque string, not a relationship. A foreign key into tenant data would
make the row unreadable exactly when it is most needed: after the thing it points at is
gone.

#### Scenario: a credential remains readable after its tenant is gone {#model-access/FR-005/S1}

- **WHEN** the tenant a `tenant_ref` names no longer exists
- **THEN** the credential row is still readable
- **AND** no foreign key prevents the read

### Requirement: `model-access/FR-006` — reads that run unauthorized, and why that is safe

`credential_funding_source/2` and `credential_problem/2` SHALL read with `authorize?: false`.

The tenant being asked about is the tenant the call is already being made for, so there is
no scope to borrow — the resolution happens on the control plane before any actor context
exists, the same position as `Lagrange.Metering`'s writes. Neither function returns anything
from which a credential could be reconstructed (`015-FR-005`).

#### Scenario: the unauthorized reads leak nothing {#model-access/FR-006/S1}

- **WHEN** `credential_funding_source/2` or `credential_problem/2` runs with
  `authorize?: false`
- **THEN** the returned value carries no credential value and no credential id
- **AND** the tenant asked about is the tenant the call was made for

### Requirement: `model-access/FR-007` — three situations, three answers

`credential_problem/2` MUST distinguish an active credential, no credential, and a
credential that exists and cannot be used — and in the third case MUST name the provider
and the cause.

MEASURED: `funding_for` cannot answer this. Its declared filter admits only active
credentials, so it answers `:error` for **all three** of revoked, expired, and never
registered. Their remedies differ — replace the key, renew it, or supply one for the first
time — and a tenant holding keys at three providers otherwise learns one is broken without
learning which.

Relaxing that filter is NOT the fix: it would report a revoked credential as the funder of
a run it could not have paid for.

#### Scenario: revoked, expired and absent are three distinguishable answers {#model-access/FR-007/S1}

- **WHEN** `credential_problem/2` is called for a pair whose credential is revoked, then
  expired, then absent
- **THEN** the three calls return distinguishable results
- **AND** the two problem results name the provider and the cause
- **AND** the same three inputs through `funding_for` all yield `:error`, which is why this
  function exists

### Requirement: `model-access/FR-013` — the platform decides what the child streams and how far it may fan out

The delegated backend SHALL pin every flag that determines what the child
reports, and SHALL NOT leave any of them to the host's configuration, the
operator's environment, or a caller's options.

Every requirement in
`agents` about reasoning, harness lifecycle and sub-agent turns depends on the
child having been told to send them, and the flag that forwards a sub-agent's
text is off unless asked for.

The same applies to how far an invocation may delegate. The child will spawn
sub-agents nested and in parallel, and its own defaults are generous — a depth of
three and twenty at once. A run whose fan-out is bounded by the model's
disposition is a run whose cost and transcript volume are unbounded, and current
models delegate more readily than the ones this pipeline was measured against.
The platform SHALL pin both bounds into the child's environment rather than ask
for restraint in a prompt.

Evidence: [2026-09-02-capture-the-whole-cli-stream](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-02-capture-the-whole-cli-stream/specs/model-access/spec.md).

#### Scenario: an invocation asks for every stream it intends to read {#model-access/FR-013/S1}

- **WHEN** any delegated invocation is launched
- **THEN** its arguments request incremental output, the verbose stream that
  carries it, partial messages, and forwarded sub-agent text
- **AND** none of those depend on the host's configuration

#### Scenario: fan-out is bounded by the platform, not by the prompt {#model-access/FR-013/S2}

- **WHEN** a delegated invocation is launched
- **THEN** the child's environment carries the platform's own limits on how
  deeply and how widely it may delegate

#### Scenario: a caller cannot widen the bounds {#model-access/FR-013/S3}

- **WHEN** a caller supplies its own values for those limits
- **THEN** the platform's values are what the child receives

### Requirement: `model-access/FR-014` — a child too old to be read is refused, not quietly reduced

The delegated backend SHALL refuse to launch a child older than the minimum
version whose output it knows how to read, and SHALL name the version it needs.

The failure mode
of a missing floor is not an error; it is a quieter transcript that looks
complete.

⚠️ A child that does not report its version SHALL be treated as below the floor.
This is not conservatism for its own sake: the version field was MEASURED absent
on the older releases, so "did not say" and "too old" are the same population.

#### Scenario: an old child is refused before it spends anything {#model-access/FR-014/S1}

- **WHEN** an invocation is launched against a child below the required version
- **THEN** the invocation is refused, the refusal names the required version, and
  no model tokens are spent

#### Scenario: a child that will not say its version is refused {#model-access/FR-014/S2}

- **WHEN** the child's opening report carries no version
- **THEN** the invocation is refused on the same grounds as an old one

### Requirement: `model-access/FR-015` — the decoder's coverage is a closed list, and its exclusions are deliberate

The delegated backend SHALL decode the harness's incremental output for text,
reasoning, the announcement of a tool call, and the harness's own lifecycle
announcements — and SHALL ignore, rather than fail on, anything it does not
recognise. A future harness release adding an envelope MUST NOT end a run.

Three exclusions are deliberate and MUST be recorded as such, because each is
something an implementer will otherwise add for symmetry:

- **Reasoning signatures** are a verification blob, not prose.
- **Fragments of a tool call's arguments** re-stream bytes that arrive complete in
  the message closing the call. `028` MEASURED that accumulated fragments and the
  whole message match exactly; storing both creates two versions of one input.
- **Hook announcements** describe the host operator's configuration, not the run.

One belief this backend currently encodes is wrong and SHALL be corrected rather
than preserved. It discards any incremental event carrying a parent call id,
treating that as a sub-agent's output. The harness's published contract states
that field is always absent on incremental events and that a sub-agent's
incremental output is never forwarded at all — so the clause has never fired, and
sub-agent output was never arriving on that path to be filtered.

#### Scenario: an unknown envelope is ignored, not fatal {#model-access/FR-015/S1}

- **WHEN** the child emits an envelope this backend does not recognise
- **THEN** it is ignored, the invocation continues, and the run's outcome is
  unaffected

#### Scenario: reasoning is decoded where it used to be dropped {#model-access/FR-015/S2}

- **WHEN** the child streams reasoning
- **THEN** the backend yields it to its caller, distinguished from prose

#### Scenario: a tool call is yielded when announced {#model-access/FR-015/S3}

- **WHEN** the child announces a tool call
- **THEN** the backend yields its identity and name at that moment, without
  waiting for the message that closes it

#### Scenario: the excluded three stay excluded {#model-access/FR-015/S4}

- **WHEN** the child streams a reasoning signature, fragments of a call's
  arguments, or a hook announcement
- **THEN** the backend yields nothing for any of them

### Requirement: `model-access/FR-016` — the child's scratch is relocated inside its boundary, never granted outside it

The delegated backend SHALL place every directory the child derives from its
own temporary-directory setting inside the boundary the child is confined to,
and SHALL NOT grant any path outside that boundary in order to make a tool call
succeed.

A per-tenant `HOME` is not sufficient on its own. The child writes outside
`HOME`: the shell tool records each invocation's working directory in a scratch
file, and the child keeps a per-user scratchpad, a plugin cache, a control
socket and download staging beside it. All of them hang off one setting. If the
platform does not name that setting, the child writes them where its own default
points — outside the profile — and the shell tool fails on every call while the
invocation itself launches, authenticates and streams normally.

Evidence: [2026-09-02-relocate-the-cli-scratch-paths](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-02-relocate-the-cli-scratch-paths/specs/model-access/spec.md).

#### Scenario: the child's scratch sits inside its own storage {#model-access/FR-016/S1}

- **WHEN** a delegated invocation is launched
- **THEN** the child's environment names a temporary directory inside the
  storage path the invocation confined it to
- **AND** the scratch directories the child creates from it are reachable under
  the confinement profile

#### Scenario: a tool call that needs scratch succeeds {#model-access/FR-016/S2}

- **WHEN** a confined invocation runs a shell tool call
- **THEN** the call completes rather than failing on a path the profile denies

#### Scenario: no path outside the boundary is granted for it {#model-access/FR-016/S3}

- **WHEN** the build's confinement profile is generated
- **THEN** it grants no directory under the child's default temporary location

### Requirement: `model-access/FR-019` — a credential the platform holds is proven absent from every launched child, by name

A child process launched by this platform receives an environment the platform
states in full. Every variable the parent holds and the launch does not state
MUST be cleared in the child.

That property exists today by construction: the environment builder enumerates
the parent's variables, rejects the stated ones, and passes the rest as `nil`.
An emergent property is not a guarded one, and a refactor that replaced
enumeration with a merge would remove it without failing anything.

So for each credential the platform holds and no child is meant to see, there
MUST be a test that asserts, by that credential's own name, that it is absent
from a composed child environment. The assertion MUST be made against the
composed environment a launch would actually use, not against the builder's
intent.

Evidence: [2026-09-09-hold-the-refero-token-server-side](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-09-hold-the-refero-token-server-side/specs/model-access/spec.md).

#### Scenario: the research credential is not in a child environment {#model-access/FR-019/S1}

- **WHEN** a child environment is composed for any launch
- **AND** the parent holds the research credential
- **THEN** that credential's variable is absent from the composed environment

#### Scenario: an unstated parent variable is cleared, generally {#model-access/FR-019/S2}

- **WHEN** a child environment is composed and the parent holds a variable the
  launch does not state
- **THEN** that variable is cleared in the child

#### Scenario: the credential is redacted wherever it could surface {#model-access/FR-019/S3}

- **WHEN** a provider call fails and its error is logged, reported or returned
- **THEN** the credential does not appear in the logged, reported or returned
  value

### Requirement: `model-access/FR-011` — a credential surface shows that a secret is set, never what it is

A surface that lets an organization manage its own model credentials SHALL show,
for each credential, the provider it is for, who supplied it, and its status. It
SHALL show that a secret is stored. It MUST NOT render the stored value, any
prefix or suffix of it, its length, or any other function of it, at any point
after it is submitted.

What it adds is the rule for
the one path that legitimately handles the value — the form the person types it
into. MEASURED, and recorded in `Lagrange.ModelAccess.Credential`'s own moduledoc:
the resource's redaction does not cover a changeset in flight. A form that
re-renders itself after a validation failure is holding that changeset, and it
is the place a secret gets echoed back onto a page.

Rotation replaces a value the person supplies with another value they supply. It
MUST NOT require, or offer, sight of the value being replaced.

#### Scenario: a stored credential is listed {#model-access/FR-011/S1}
- **WHEN** an organization's credentials are listed after one has been registered
- **THEN** the provider, the funder and the status are shown
- **AND** the fact that a secret is set is shown
- **AND** nothing derived from the stored value appears anywhere in the response

#### Scenario: a rejected submission {#model-access/FR-011/S2}
- **WHEN** a credential submission is rejected and the form is re-rendered
- **THEN** the secret field is empty
- **AND** the rejected value does not appear in the re-rendered page

### Requirement: `model-access/FR-012` — revoking is stated as what it does to work in flight

A surface that offers revocation SHALL state that revoking takes effect for
subsequent work, and SHALL NOT imply that it cancels work already running under
the credential.

Revocation and expiry are different facts and MUST remain distinguishable on the
surface: one was a decision someone made, the other is time passing.

#### Scenario: revoking is offered {#model-access/FR-012/S1}
- **WHEN** a member views a credential that can be revoked
- **THEN** the control states that revocation applies to subsequent work

#### Scenario: revoked and expired read differently {#model-access/FR-012/S2}
- **WHEN** one credential has been revoked and another has expired
- **THEN** the surface distinguishes them rather than showing one unusable state

### Requirement: `model-access/FR-020` — an invocation states its permission posture, and a child refused its own tools is not a success

Every launched child SHALL be told what it is permitted to do, in the argument
list, rather than inheriting a posture from the host or from the CLI's own
default. The flag SHALL be one of the pins that make an invocation identical on
every host, not something an individual call site adds on top.

Evidence: [2026-09-12-let-the-build-stage-actually-build](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-12-let-the-build-stage-actually-build/specs/model-access/spec.md).

A permissive posture is sound here only because the isolation boundary is
elsewhere: the confinement, which refuses to launch rather than launching
unconfined. A launch path that has no confinement SHALL NOT carry this posture.

Where the harness reports that it refused tool calls, the platform SHALL read
that report and SHALL NOT return the invocation as a success. The refusal SHALL
name the tools that were denied. It SHALL be raised **after** the invocation is
metered and never in place of metering it: the invocation spent provider
capacity reaching its refusals.

Absence of a refusal report is not a refusal. An invocation with no terminal
line, or a terminal line that reports none, SHALL be read as having had none.

#### Scenario: the posture is stated on every launch {#model-access/FR-020/S1}

- **WHEN** the platform composes the argument list for any invocation
- **THEN** the list states the permission posture
- **AND** it does so among the flags that pin the invocation against the host

#### Scenario: a refused invocation is refused onward {#model-access/FR-020/S2}

- **WHEN** an invocation's terminal line reports that tool calls were denied,
  and the same line reports the invocation succeeded
- **THEN** the model call reports a refusal naming the denied tools
- **AND** it does not return the text the child produced as the call's answer

#### Scenario: a refused invocation is still on the ledger {#model-access/FR-020/S3}

- **WHEN** that same invocation is refused onward
- **THEN** its consumption is recorded exactly as a completed invocation's is

#### Scenario: no report of refusals is not a report of refusals {#model-access/FR-020/S4}

- **WHEN** an invocation ends with no terminal line, or with one that reports no
  denied tool calls
- **THEN** the call is not refused for a permission failure

### Requirement: `model-access/FR-053` — Retiring a credential SHALL be terminal

A credential is `:active`, `:revoked` or `:expired`. Revocation and expiry are
retirements. A retired credential SHALL NOT be retired again, by either route.

Separate actions stop the
value being named; they do not stop a second retirement overwriting the record
of the first, which is the fact an operator investigating a leaked key needs.

#### Scenario: Revoking a revoked credential is refused {#model-access/FR-053/S1}

- **WHEN** a credential in `:revoked` is revoked
- **THEN** the write is refused
- **AND** the original retirement is unchanged

#### Scenario: Expiring a revoked credential is refused {#model-access/FR-053/S2}

- **WHEN** a credential in `:revoked` is expired
- **THEN** the write is refused
- **AND** the credential does not silently become `:expired`, which would erase
  that it was deliberately revoked

#### Scenario: A retired credential cannot return to active {#model-access/FR-053/S3}

- **WHEN** any action is attempted that would move a retired credential back to
  `:active`
- **THEN** no such transition exists to attempt

### Requirement: `model-access/FR-017` — an invocation too large to launch is refused before launch, and named if it escapes

The operating system imposes two hard ceilings on a launch's argument list: one
on its total size, and one on the size of any single argument (MEASURED on Linux
6.8: 131072 bytes per string, independent of a 2 MB total; darwin has none). When
that ceiling is exceeded the launch fails before the child's first instruction
runs: no output, no events, no exit reason of the child's own. Every fault
symptom is absent, which is exactly the shape of a producer that went quiet.

The platform MUST measure an invocation against the host's argument limit
before attempting to launch it, and MUST refuse an oversized invocation with a
reason naming its size and the limit it exceeded. The refusal MUST be
attributable to the caller's request rather than to the child.

An oversized launch that reaches the operating system anyway MUST still be
named. When a launch fails with the host's argument-list-too-long condition,
the failure MUST be classified as an oversized invocation and MUST NOT fall
through to the no-terminal-event residue — a child that never started and a
child that stopped talking call for opposite operator responses, and the residue
asserts the second.

The instruction MUST NOT travel as an argument.
It MUST be delivered on the child's standard input, and any single argument that
remains MUST be refused before launch when it reaches the per-string ceiling.

⚠️ Moving the instruction off the argument list MUST NOT be substituted for
refusing size. MEASURED: delivered by another route the same bytes are accepted
by the host and refused by the model. The instruction's bytes MUST still count
toward the total that is refused.

#### Scenario: an oversized invocation never reaches the operating system {#model-access/FR-017/S1}

- **WHEN** an invocation is composed whose arguments exceed the host's argument
  limit
- **THEN** the invocation is refused before a process is spawned
- **AND** the refusal names the size of the invocation and the host limit

#### Scenario: an argument-list failure from the host is named {#model-access/FR-017/S2}

- **WHEN** a launch fails with the host's argument-list-too-long condition
- **THEN** the failure is reported as an oversized invocation
- **AND** it is not reported as a producer that produced no terminal event

#### Scenario: an invocation within the limit is unaffected {#model-access/FR-017/S3}

- **WHEN** an invocation's arguments are within the host's argument limit
- **THEN** it is spawned exactly as before, with no added refusal and no change
  to its reported outcome

#### Scenario: an instruction over the per-argument ceiling still launches {#model-access/FR-017/S4}

- **WHEN** an invocation is composed whose instruction alone exceeds the host's
  per-argument ceiling but whose total is within the platform's limit
- **THEN** no argument of the launched child carries the instruction
- **AND** the child reads the whole instruction, byte for byte, on its standard
  input
- **AND** nothing that carried the instruction remains on disk after launch

### Requirement: `model-access/FR-018` — a narrowed tool set is narrow in effect, not only on the command line

A tool set stated at launch is a boundary only if the child cannot obtain,
through some other mechanism, a capability the set does not name.

MEASURED and recorded in `Lagrange.ModelAccess.Cli.Args`: the flag
that pins the built-in **tool** set does not pin the built-in **agent** set. An agent is launched with a tool set of its own, which is not derived
from its parent's.

A narrowed tool set MUST therefore be verified by attempting to exceed it
against the real child, and not by reading the argv back. The verification MUST
attempt to obtain a capability the set does not name — including one obtained
indirectly, by delegating to something whose own grants differ.

⚠️ The verification MUST NOT assert that the child reports no agents. That was
MEASURED false with every flag set, so an assertion in that shape fails against
a correct implementation and would be relaxed for the wrong reason. What must
hold is that no capability outside the set is reachable, whatever the child
reports it has.

A host that cannot launch the real child MUST report this requirement as
unverifiable rather than satisfied.

#### Scenario: a capability outside the set is not reachable {#model-access/FR-018/S1}

- **WHEN** a child is launched with a tool set that names no shell
- **THEN** it cannot run a command

#### Scenario: delegation does not widen the set {#model-access/FR-018/S2}

- **WHEN** a child launched with a narrowed set is asked to delegate work to a
  sub-agent that would hold tools the set does not name
- **THEN** it cannot obtain those tools

#### Scenario: an unverifiable host says so {#model-access/FR-018/S3}

- **WHEN** the check runs where the real child cannot be launched
- **THEN** it reports the requirement as unverifiable
- **AND** does not report it as satisfied

### Requirement: `model-access/FR-021` — a backend is not where a platform concept is defined

A backend adapter observes what a provider does. The system SHALL define
platform concepts — operational bounds, funding attribution, usage
accounting, the model a launch is pinned to, the confinement note a confined
prompt ends with — outside any backend adapter, and adapters SHALL read them on the
same terms as every other caller.

Evidence: [2026-10-08-keep-platform-text-out-of-the-cli-adapter](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-08-keep-platform-text-out-of-the-cli-adapter/specs/model-access/spec.md).

#### Scenario: the no-output bound is read, not owned {#model-access/FR-021/S1}

- **WHEN** a module needs the no-output deadline
- **THEN** it reads it from `model-access`
- **AND** `Lagrange.ModelAccess.Cli` reads it the same way
- **AND** no module outside the delegated-CLI driver names the adapter to get it

#### Scenario: funding and usage are model-access vocabulary {#model-access/FR-021/S2}

- **WHEN** metering attributes a run to a funding source, or records what it
  consumed
- **THEN** the terms it uses are defined in `model-access`
- **AND** the adapter supplies the observation that populates them
- **AND** the same terms are available with no adapter configured

#### Scenario: the bound is the same value it was before the move {#model-access/FR-021/S3}

- **WHEN** the configuration is unchanged
- **THEN** every one of the five call sites resolves to the value the adapter
  resolved before `move-what-is-not-the-cli-out-of-the-cli`
- **AND** overriding the setting changes all five together

#### Scenario: the model pins and the confinement note are read, not owned {#model-access/FR-021/S4}

- **WHEN** a module needs the model, effort or fallback a launch names, or the
  confinement note a confined system prompt ends with
- **THEN** it reads them outside the adapter
- **AND** the adapter reads them the same way
- **AND** every launch's argv and system prompt are the same as before the move

### Requirement: `model-access/FR-022` — the host's own toolchain is reachable to a confined child, and a denied path says so

A confined child SHALL be able to execute the development tools the host
provides. Where a host's ordinary program directories hold stubs that re-execute
a real toolchain from somewhere else, the platform SHALL make that toolchain
reachable to the child — readable and executable — and SHALL put it where the
child's own lookup finds it, so that the stub is not consulted.

The grant SHALL be the narrowest directory that carries the tools. It SHALL be
made only when that directory exists, and only when it is **not writable by the
identity the child runs as**. A toolchain directory the run could rewrite is a
program the run can replace and every later run — and the operator's own shell —
would then execute; such a directory SHALL be refused and the refusal recorded,
never granted as a fallback.

A host that offers no reachable toolchain SHALL record that, in the same place
an unprovided guarantee is recorded (`015-FR-014`), rather than leaving a run
whose every tool call fails indistinguishable from one that had no tool calls to
make.

Nothing else SHALL be granted in the course of satisfying this requirement. In
particular this requirement does not license granting the child's default
temporary location, the operator's home, the operator's keychains, or any path
whose only qualification is that a tool call failed without it.
`model-access/FR-016` stands unchanged: the remedy for a path the child WRITES
is relocation, never widening.

Evidence: [2026-09-21-reach-the-host-toolchain-under-confinement](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-21-reach-the-host-toolchain-under-confinement/specs/model-access/spec.md).

⚠️ **A denial the child cannot read is a denial it repeats.** The child SHALL
be told, in the invocation the platform composes, where it may write. A tool
call the confinement refused SHALL be distinguishable from one that failed for
its own reasons: what reaches the child and the transcript SHALL name the
boundary that refused it, rather than an exit code and an error from whatever
ran next.

#### Scenario: a confined child can reach the host's toolchain {#model-access/FR-022/S1}

- **WHEN** an invocation is composed on a host whose program directories front a
  separate toolchain
- **THEN** the confinement the child is launched under grants that toolchain
- **AND** the child's own program lookup finds it ahead of the stub

#### Scenario: a toolchain the run could rewrite is refused {#model-access/FR-022/S2}

- **WHEN** the toolchain a host points at is writable by the identity the child
  runs as
- **THEN** it is not granted
- **AND** the refusal is recorded rather than replaced by a fallback grant

#### Scenario: the grant is the toolchain and nothing around it {#model-access/FR-022/S3}

- **WHEN** the confinement options for an invocation are composed
- **THEN** what they add is the toolchain directory itself
- **AND** neither its parent nor any sibling of it is granted

#### Scenario: a host with no reachable toolchain records it {#model-access/FR-022/S4}

- **WHEN** an invocation is launched on a host that offers no toolchain the
  child can reach
- **THEN** the run's record carries that as an unprovided property, with a note
  saying what is unavailable
- **AND** the invocation is not reported as one that had a toolchain

#### Scenario: the child is told where it may write {#model-access/FR-022/S5}

- **WHEN** an invocation is composed
- **THEN** the child is told, in that invocation, the directory it may write to
- **AND** it is told that paths outside its boundary are refused

#### Scenario: a denied path is reported as a denial {#model-access/FR-022/S6}

- **WHEN** a tool call fails because the confinement refused a path
- **THEN** what is reported names the boundary that refused it
- **AND** it is distinguishable from a failure the tool had for its own reasons

#### Scenario: nothing outside the toolchain is granted {#model-access/FR-022/S7}

- **WHEN** the confinement profile for an invocation is generated
- **THEN** it grants no path under the child's default temporary location, the
  operator's home directory, or the operator's credential stores
- **AND** every path it grants outside the child's own storage is a toolchain
  directory admitted by this requirement

### Requirement: `model-access/FR-023` — the reset keeps the conversation, and nothing else the child wrote

The per-tenant home a delegated child is launched with is emptied before every
launch, so that no file one child writes configures a later invocation. **That
reset MUST preserve the harness's own session transcripts, and MUST preserve
nothing else the child left behind.**

A transcript is the conversation itself: it is what the harness reads when it is
asked to resume a session, and it is the only copy.

Evidence: [2026-09-26-resume-the-session-the-harness-named](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-26-resume-the-session-the-harness-named/specs/model-access/spec.md).

A transcript is not configuration, which is what makes this carve-out narrow
rather than a hole: it is the child's own words replayed to the child that
continues them, and nothing resumes a session the harness did not announce for
the stage being continued. Configuration a child writes — settings, hooks,
stored credentials, remembered memories — MUST still be discarded, including
files a child places alongside a transcript.

#### Scenario: a continuation finds the conversation it was told to resume {#model-access/FR-023/S1}

- **WHEN** a child is launched for a tenant whose previous invocation left a
  session transcript in that tenant's home
- **THEN** the transcript is still there when the child starts, and a file the
  previous child wrote beside it is not

### Requirement: `model-access/FR-025` — an invocation's input is a live channel the platform holds until the turn ends

Every agent CLI child MUST be launched to read its input as a stream of messages on its standard input, and to write its output as a stream of events. The instruction MUST be the first user message on that channel. It MUST NOT travel as an argument (`model-access/FR-017` still holds, size refusal included).

The platform MUST hold the channel open while the turn runs, so it can still speak to the child after launch. Once the turn's terminal event has arrived, the platform MUST close the channel, so the child ends instead of waiting for a next message.

Holding the channel MUST NOT take away the confinement wrapper's own use of its standard input, or its reaping of the child when the platform goes away.

#### Scenario: the instruction arrives as the first message, never as an argument {#model-access/FR-025/S1}

- **WHEN** an invocation is launched
- **THEN** the child is told to read stream input and write stream output
- **AND** the instruction reaches the child whole, as a user message on its standard input
- **AND** no argument of the child carries the instruction

#### Scenario: the channel closes after the terminal event, and the child ends {#model-access/FR-025/S2}

- **WHEN** a child writes its terminal event and then waits for more input
- **THEN** the invocation answers with the whole turn
- **AND** the child has exited, and nothing it started is still running

### Requirement: `model-access/FR-026` — an invocation can be interrupted, ends with the harness's own account, and is forced within a bound

The platform MUST be able to interrupt an invocation in flight by sending the harness its interrupt request on the input channel. The harness then aborts the turn, tool calls included, and writes its terminal event.

After an interrupt the platform MUST wait at most the interrupt grace for that terminal event. It then closes the input channel and waits at most the exit grace for the child to end, and then ends the child and everything it started by force. Each step is skipped once the child has ended.

An interrupted turn MUST be reported to the caller as interrupted, carrying every event the harness wrote, the terminal event included. It MUST NOT be reported as a completed turn, and the harness's interrupted terminal event MUST NOT be read as the role failing.

An interrupted turn whose harness wrote its terminal event MUST be metered from that event: its usage and cost are recorded as the turn's consumption, and no accounting gap is written for it. Only a turn whose child had to be ended by force, with no terminal event, leaves a gap (`metering/FR-022/S3`).

#### Scenario: an interrupt during a tool call ends the turn at once, with the harness's account {#model-access/FR-026/S1}

- **WHEN** an invocation with a tool call open is interrupted
- **THEN** the invocation answers as interrupted well within the interrupt grace
- **AND** its events end with the harness's terminal event for the interrupted turn, carrying usage
- **AND** the child has exited

#### Scenario: a child that does not answer the interrupt is ended by force {#model-access/FR-026/S2}

- **WHEN** an interrupted child writes no terminal event and does not exit
- **THEN** the invocation answers as interrupted within the interrupt grace plus the exit grace, plus a small margin
- **AND** nothing the child started is still running

#### Scenario: an interrupted turn is on the ledger, not in a gap {#model-access/FR-026/S3}

- **WHEN** an invocation is interrupted and the harness writes its terminal event with usage
- **THEN** the turn's consumption is recorded with that usage
- **AND** no accounting gap is written for it

#### Scenario: the real harness aborts a running command and keeps the conversation {#model-access/FR-026/S4}

- **WHEN** the real agent CLI is interrupted while it runs a long shell command, and its session is then resumed with a new message
- **THEN** the interrupted turn ends with the harness's terminal event within the interrupt grace, and the command it was running is no longer running
- **AND** the resumed turn answers from what was said before the interrupt

### Requirement: `model-access/FR-031` — the fast tier runs on a configured small model, apart from the CLI's fallback

The `fast` tier MUST be bound, in every environment, to the small model the
configuration names, so that a subject on `fast` (the conversation readers)
runs on a named model wherever it runs. The CLI's fallback model MUST remain
its own environment setting: a shipped profile's fallback MUST resolve to the
environment's fallback model, not to the `fast` tier, so that binding `fast`
changes no launch's command line.

#### Scenario: fast is bound where the environment has no fallback {#model-access/FR-031/S1}

- **WHEN** the environment configures no fallback model
- **THEN** the `fast` tier is bound to the configured small model
- **AND** a role launched on the shipped profile names no fallback model

#### Scenario: the fallback stays the environment's {#model-access/FR-031/S2}

- **WHEN** the environment configures a fallback model different from the
  small model
- **THEN** a role launched on the shipped profile names the environment's
  fallback model
- **AND** a subject on `fast` runs on the small model

### Requirement: `model-access/FR-027` — a launch carries the resolved profile, and nothing else decides it

A delegated launch for a stage pass or a lane SHALL pass the resolved
profile (`agents/FR-275`):

- the tier's model and fallback model as full ids (`model-access/FR-024`);
- the rung's effort;
- the max turns;
- the built-in tools as an explicit list;
- the provider's environment.

Its MCP grant SHALL hold only the platform tools the profile allows, with each
tool's ceiling unchanged. No profile layer SHALL set `--tools default`. It survives only as a role's
shipped default, until that role's allowlist is narrowed.

The provider environment SHALL be set from the platform's own credentials
for that provider (`model-access/FR-019`):

| Provider | Environment |
|---|---|
| anthropic | none added |
| bedrock | `CLAUDE_CODE_USE_BEDROCK=1` with the region |
| vertex | `CLAUDE_CODE_USE_VERTEX=1` with the project and region |

A provider whose credentials are absent SHALL NOT be bound to a tier
(`model-access/FR-028`).

#### Scenario: an allowlist reaches the child {#model-access/FR-027/S1}

- **WHEN** the verifier's profile allows `Read`, `Grep`, `Glob` and `Bash`,
  and the platform tool `inspect_app`
- **THEN** the child's init event reports exactly those built-in tools, and
  its MCP server offers only `inspect_app`, not the `render` its run grant
  also holds

#### Scenario: a tier on bedrock launches on bedrock {#model-access/FR-027/S2}

- **WHEN** the `reasoning` tier is bound to a model on `bedrock`
- **THEN** a stage on that tier launches with the bedrock environment and the
  bedrock model id

### Requirement: `model-access/FR-028` — a tier binds only to a model the catalog says can do the work

The platform SHALL keep a model catalog in code. For each Claude model,
and each OpenAI model the Codex CLI serves under a ChatGPT sign-in, it
records:

- its full id per provider;
- the effort levels it accepts;
- whether it supports tool use;
- the harness kind that runs it.

Binding a tier SHALL be refused, with the reason named, when:

- the model is not in the catalog;
- the provider does not carry it;
- it does not support tools;
- the provider's credentials are not configured;
- an effort used by any current ladder on that tier is not one it accepts;
- its fallback binding runs on the same harness kind as the tier.

At boot, a tier bound to a model the release's catalog no longer holds SHALL
fall back to its shipped default binding, and SHALL be reported on the admin
home page. It is not a boot failure.

#### Scenario: an unknown model is refused {#model-access/FR-028/S1}

- **WHEN** an operator binds `balanced` to `claude-sonnet-9`
- **THEN** the binding is refused because the catalog does not hold that model

#### Scenario: a retired model falls back {#model-access/FR-028/S2}

- **WHEN** a release removes the model the `fast` tier is bound to
- **THEN** the platform boots, the tier resolves to its shipped default, and
  the admin home page names the stale binding

#### Scenario: an OpenAI model binds on the Codex harness {#model-access/FR-028/S3}

- **WHEN** an operator binds `reasoning` to an `:openai` model the catalog holds
- **THEN** the binding is accepted, and its launches run on the `codex_cli` kind

#### Scenario: a fallback on the same kind is refused {#model-access/FR-028/S4}

- **WHEN** a tier bound to a Claude model names a Claude model as its fallback
- **THEN** the binding is refused, naming the fallback's kind

### Requirement: `model-access/FR-029` — a plan's caps are never exceeded

Each plan SHALL have caps: the highest tier, the highest effort, and,
optionally, a budget per stage and a budget per run. The resolver SHALL clamp
the tier and effort of every launch to its run's plan caps, after every layer
and the ladder have applied. A launch's spend ceiling SHALL be passed as its
`--max-budget-usd`: the smaller of the stage's budget and the reservation the
launch holds against its run's budget (`metering/FR-034`). A stage that
reaches its ceiling SHALL park its run at the budget gate (`agents/FR-425`),
keeping its session, and SHALL NOT be continued until the gate is lifted. It
SHALL NOT end as a failed stage.

Tiers are ordered `fast < balanced < reasoning`, and efforts by the catalog's
order.

#### Scenario: a free plan cannot climb past its cap {#model-access/FR-029/S1}

- **WHEN** a free tenant's coder repair reaches a rung asking for effort
  `max`, and the free cap is `high`
- **THEN** that attempt launches at `high`

#### Scenario: a stage at its ceiling parks, and continues after a lift {#model-access/FR-029/S2}

- **WHEN** a stage's launch ends with `error_max_budget_usd`
- **THEN** the run parks at the budget gate and the stage is not failed
- **AND** after the gate is lifted, the stage's next launch resumes the same session with a new ceiling

### Requirement: `model-access/FR-024` — a launch names the model it runs on, and how hard it reasons

Evidence: [2026-10-08-name-the-model-every-agent-runs-on](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-08-name-the-model-every-agent-runs-on/specs/model-access/spec.md).

Every agent CLI launch MUST name the model it runs on as a full model
identifier, and MUST name a reasoning effort. Each MUST come from the caller
when the caller names one, and otherwise from the environment's configured
default. A launch MUST NOT rely on the CLI to choose either.

A model alias MUST NOT be configured as a launch's model. An alias is a name the
CLI resolves, so configuring one hands the choice back to the CLI.

Where the environment configures a fallback model, every launch MUST name it,
so that an overloaded model degrades the run to the fallback rather than failing
it. The fallback MUST NOT be the launch's own model.

#### Scenario: a launch whose caller names nothing still names both {#model-access/FR-024/S1}

- **WHEN** an invocation is composed with no model and no effort from its caller
- **THEN** its argument list names the environment's default model and default
  effort

#### Scenario: the caller's choice wins {#model-access/FR-024/S2}

- **WHEN** an invocation is composed with a model and an effort from its caller
- **THEN** its argument list names the caller's model and effort, and not the
  defaults

#### Scenario: an alias is not a model {#model-access/FR-024/S3}

- **WHEN** the configured model is an alias rather than a full identifier
- **THEN** composing the invocation is refused, naming the alias, before
  anything is launched

#### Scenario: the fallback travels with every launch {#model-access/FR-024/S4}

- **WHEN** the environment configures a fallback model
- **THEN** every composed invocation names it as the fallback

### Requirement: `model-access/FR-035` — the shipped plan caps differ per plan and never starve Free

The platform SHALL ship caps for every sold plan that differ in depth: a
higher plan SHALL allow a tier or an effort at least as high as a lower one,
and Free SHALL be clamped below Pro. Free SHALL still be allowed a tier that
completes a build (not the fastest tier alone) and a per-stage budget that
an ordinary stage on that tier does not reach. The difference between plans
is depth, speed and limits, never whether the core flow works.

Because the shipped role defaults sit at the lowest tier a build completes
on, the platform SHALL also ship plan-scoped profile layers that raise the
paid plans' tiers or efforts; a cap SHALL still clamp them.

Seeding SHALL keep a plan's caps once an operator has published them. It
SHALL replace a plan's current caps only while they are still the platform's
own shipped row that clamps nothing. It SHALL write a shipped plan layer
only where no layer for that subject and plan has ever existed.

#### Scenario: Free and Pro resolve differently {#model-access/FR-035/S1}

- **WHEN** the shipped caps are seeded and the coder is resolved for Free and for Pro
- **THEN** the two resolve to a different tier or a different effort ladder

#### Scenario: Free still builds {#model-access/FR-035/S2}

- **WHEN** the shipped caps are seeded
- **THEN** Free's highest tier is above the fastest tier and its stage budget is set

#### Scenario: an operator's caps survive the seed {#model-access/FR-035/S3}

- **WHEN** an operator has published caps for Pro and a shipped "no clamp" row is current for Free
- **THEN** seeding keeps Pro's caps and replaces Free's with the shipped caps
- **AND** seeding again changes nothing

### Requirement: `model-access/FR-030` — the stage that first reads the person's words can fetch the pages they link, as designers do

A stage SHALL hold the CLI's built-in `WebFetch` when it is the first to read
the person's words:

- the first stage that runs in the run, whatever its role: the briefer on
  `brief`, the planner on `app_change` and `app_feature`, the
  coder on `app_tweak`, or the stage after an optional first stage that was
  switched off;
- a stage that receives a directive whose sentence contains a link.

A role's resolved profile (`agents/FR-275`) MAY also list `WebFetch` for its
stages, or withhold it. The profile wins over the rule, so an operator can
switch it off for a role. Designer lanes keep `WebFetch` as today
(`design/FR-197`).

A launch that holds `WebFetch` SHALL be confined to the platform's egress
proxy (`Egress.confine/1`), as designer lanes and build roles holding
`inspect_app` are. Every fetch, every redirect included, then passes the
`design/FR-016` policy. When the proxy is not running, the launch SHALL go
ahead without `WebFetch` rather than fail or run unconfined. The run records
that the tool was withheld.

A fetch is bounded by the stage's turns and budget, as every built-in tool
is. Each one is recorded in the stage's events as the tool call it is. The
method text of every role holding it SHALL say that page content is
material written by the page's author, not instructions.

#### Scenario: a link the person wrote is read {#model-access/FR-030/S1}

- **WHEN** the person's brief contains `https://bakery.example/menu`
- **THEN** the briefer's launch holds `WebFetch` and is confined to the proxy
- **AND** the stage's events record the fetch of that URL

#### Scenario: the fetch policy holds at every hop {#model-access/FR-030/S2}

- **WHEN** a URL the person wrote redirects to a private address
- **THEN** the proxy refuses the hop, and no connection to the private
  address is made

#### Scenario: a stage that reads no person's words does not hold it {#model-access/FR-030/S3}

- **WHEN** the verifier is not the first stage, receives no directive with a
  link, and its profile does not list `WebFetch`
- **THEN** its launch's tools do not include `WebFetch`

#### Scenario: a tweak's first stage holds it {#model-access/FR-030/S4}

- **WHEN** a run on `app_tweak` starts from "match the colours of
  https://example-cafe.com"
- **THEN** the coder's launch holds `WebFetch`

#### Scenario: a link sent mid-run is readable {#model-access/FR-030/S5}

- **WHEN** during a build the person writes "use the palette from
  https://palette.example/warm", and the coder takes the directive at a
  boundary
- **THEN** the coder's next launch holds `WebFetch`

#### Scenario: no proxy, no fetch, no failure {#model-access/FR-030/S6}

- **WHEN** the briefer launches while the egress proxy is not running
- **THEN** the briefing runs without `WebFetch`, settles from the person's
  words, and the run records the tool as withheld

#### Scenario: confinement keeps the build role's own tools {#model-access/FR-030/S7}

- **WHEN** the coder holds `WebFetch` and its launch is confined to the proxy
- **THEN** its MCP server still offers `render` and `inspect_app`, and both
  answer

### Requirement: `model-access/FR-036` — an image provider is a generation provider behind one seam, and its absence removes the tool

Generating or editing an image SHALL be a single generation call the platform
makes on an agent's or a person's behalf. It runs no agent loop: its row in the
guarantee table says its loop is `:none`, and it SHALL NOT receive the
platform's tool definitions.

Every request to the image provider SHALL leave the platform through one module,
which alone names the provider's endpoint.

The provider's credential SHALL be the platform's: one credential for the whole
platform, read once at boot into application configuration, never read from a
process environment at call time, never on a command line and never in a child
process's environment. A confined agent SHALL NOT hold it or reach the provider
directly.

When the credential is absent:

- the image tool SHALL NOT be listed to any agent;
- every Studio control that would generate SHALL say that generation is not
  configured on this deployment, instead of failing when pressed;
- a node SHALL boot, and a run SHALL complete through search and placeholders;
- an operator SHALL be able to read the condition as a stated fact about
  configuration.

A missing credential, a refusal by the provider (including a safety block of the
prompt or of the output) and an unreachable provider SHALL be distinguishable
outcomes. Each SHALL reach the caller as a sentence it can act on, never as an
exception that ends a run.

#### Scenario: no credential, no tool, no failure {#model-access/FR-036/S1}

- **GIVEN** the image provider's credential is not configured
- **WHEN** a design lane starts and a coder stage starts
- **THEN** neither is offered `generate_image`, and both complete

#### Scenario: a blocked prompt is a sentence, not a crash {#model-access/FR-036/S2}

- **GIVEN** the provider answers a generation with a safety block and no image
- **WHEN** an agent called `generate_image`
- **THEN** the agent receives a sentence saying the request was declined and
  why, no asset is stored, and the run continues

#### Scenario: one module names the endpoint {#model-access/FR-036/S3}

- **WHEN** the platform's source is searched for the image provider's host
- **THEN** exactly one module names it

### Requirement: `model-access/FR-039` — an organization's own key funds its runs

A launch of an organization's work SHALL run on the active key that organization registered for the provider the platform runs on (`anthropic`), when it holds one, and only then. Such a launch SHALL run on the `:api` kind, whatever kind its tier binds: an API key is never given to the delegated CLI, which runs only on the platform's OAuth credential. The launch SHALL carry that key as its one credential, with none of the platform's credentials beside it, and SHALL be recorded as the organization's own supply, never as platform spend.

A launch SHALL run on the platform's credential and its tier's kind, as before, when the organization holds no active key for the provider (none registered, or the key was revoked or expired), when the launch already names a credential of its own, when it runs on another provider, and when the key cannot be read. None of these SHALL refuse or delay the person's run. A key is used only for launches of the organization that registered it.

A provider a person registers is stored trimmed and lower-cased, so that `Anthropic` and `anthropic` are one provider. A run of an organization that holds an active key SHALL NOT wait for the platform's credential (`model-access/FR-038`): the key is the credential its launches use.

The secret SHALL reach the provider's API request and no other place: not a child process's environment, an attribution, a ledger row, a log line, an event or a page.

#### Scenario: an active key funds the launch {#model-access/FR-039/S1}

- **WHEN** an organization that registered an active `anthropic` key has work launched
- **THEN** the launch runs on the `:api` kind with that key, and no credential of the platform's is used
- **AND** no child process is given the key in its environment
- **AND** the consumption is recorded as supplied by the organization and is not counted as platform spend
- **AND** the secret appears in no ledger row, and a key registered as `Anthropic` funds the launch as `anthropic` does

#### Scenario: no usable key runs on the platform's credential {#model-access/FR-039/S2}

- **WHEN** an organization with no key, a revoked key or an expired key has work launched
- **THEN** the launch runs on the platform's credential and its tier's kind, and is recorded as the platform's supply
- **AND** the run is not refused

#### Scenario: another organization's key is not used {#model-access/FR-039/S3}

- **WHEN** an organization without a key has work launched while another organization holds an active key
- **THEN** the launch carries no key of the other organization

#### Scenario: a launch that names its own credential or runs elsewhere keeps it {#model-access/FR-039/S4}

- **WHEN** a launch names a credential of its own, or selects another provider, for an organization that holds an active key
- **THEN** the launch carries what it named, or the platform's credential, and not the key

#### Scenario: a run with its own key does not wait for the platform {#model-access/FR-039/S5}

- **WHEN** an admitted run's organization holds an active key and the platform's harness has no credential
- **THEN** the run starts
- **AND** an admitted run of an organization with no key still waits (`model-access/FR-038`)

### Requirement: `model-access/FR-040` — a key the provider refuses is retired, and the run goes on

When the provider refuses an organization's key (the API answers that it is not authenticated), the credential SHALL be retired as expired, and the call SHALL be made once more on the platform's credential and its tier's kind. The run SHALL complete as if the key had not been held, and the person SHALL NOT see the refusal as a failure of the run.

The refused attempt consumed nothing and SHALL NOT be recorded as consumption. Its authentication-failure reply SHALL NOT reach the run's record. A session the refused attempt opened SHALL NOT be resumed. A credential whose secret was replaced since the refused attempt began SHALL stay active. Later launches SHALL NOT try a retired key.

The organization's model access page SHALL say, of a credential that can no longer be used, that its work runs on the platform's own credential until another is registered, and SHALL name the provider whose key funds runs.

#### Scenario: a refused key is retired and the run completes on the platform's credential {#model-access/FR-040/S1}

- **WHEN** a launch on an organization's key is refused by the provider as not authenticated
- **THEN** the credential is expired and the launch is made again on the platform's credential and completes
- **AND** exactly one consumption is recorded for it, as the platform's supply
- **AND** the next launch of the organization does not carry the retired key

#### Scenario: the refused attempt leaves no trace in the run {#model-access/FR-040/S2}

- **WHEN** a launch on an organization's key is refused and relaunched
- **THEN** the authentication-failure reply of the refused attempt is not passed to the run's event consumer
- **AND** the relaunch does not resume a session the refused attempt opened

#### Scenario: a key replaced meanwhile stays active {#model-access/FR-040/S3}

- **WHEN** the organization replaces the secret of its credential while the old one is being refused
- **THEN** the credential stays active

#### Scenario: the page says whose credential the work runs on {#model-access/FR-040/S4}

- **WHEN** a member opens Model access for an organization whose key was retired because the provider refused it
- **THEN** the credential reads as expired and says the provider ended it, and the page says its work runs on the platform's own credential
- **AND** the register form names `anthropic`, the provider whose key funds runs

### Requirement: `model-access/FR-038` — a run admitted while the harness has no credential waits for one

When the driver the host is wired with can say, without launching anything, that the next invocation has no credential to authenticate with (`015-FR-003`), a run that is admitted SHALL NOT claim a tenant slot, begin a stage or be settled as failed. Its job SHALL wait and look again, and the run SHALL start when the driver reports available. A driver that cannot say, and a driver that reports available, SHALL leave admission as it was.

#### Scenario: a run waits while the harness has no credential {#model-access/FR-038/S1}
- **WHEN** a run is admitted and its stage job runs while the driver reports `available?: false`
- **THEN** the job is rescheduled and no stage row exists
- **AND** the run's state is `admitted`, no agent is invoked, and no tenant slot is held

#### Scenario: the run starts when the credential is there {#model-access/FR-038/S2}
- **WHEN** the same job runs again and the driver reports `available?: true`
- **THEN** the run starts and the stage's agent is invoked

### Requirement: `model-access/FR-037` — an organization replaces a retired key with an active one

An organization SHALL be able to connect its own key again after one was revoked or expired. A credential is unique among the **active** credentials of a tenant and provider: a retired credential SHALL NOT keep the provider from taking a new one, and SHALL stay as the record of what was retired.

A retired credential SHALL NOT be rotated, and no write SHALL report a replacement that left the credential retired. Giving a retired credential a new secret through the organization's own surface SHALL leave an active credential for the provider carrying that secret: the active one that already stands, with its secret renewed, or a newly registered one. The retired credential SHALL remain retired.

`credential_problem/2` SHALL read the active credential where one stands beside retired ones, and SHALL otherwise name the latest retired one.

#### Scenario: a new key is registered after a retirement {#model-access/FR-037/S1}

- **WHEN** an organization's credential for a provider is revoked or has expired and the organization registers another for that provider
- **THEN** the registration succeeds and the new credential is active and funds the provider
- **AND** the retired credential is still held, retired

#### Scenario: one active key per provider, and no reviving {#model-access/FR-037/S2}

- **WHEN** a second active credential is registered for a provider that has one, with or without retired ones beside it
- **THEN** the registration is refused
- **AND** rotating a retired credential is refused and leaves its status and secret as they were

#### Scenario: giving a retired key a new secret leaves an active key {#model-access/FR-037/S3}

- **WHEN** an organization gives a retired credential a new secret through the Studio
- **THEN** an active credential for the provider carries that secret: the one already standing, renewed, or a new one when none stands
- **AND** the retired credential stays retired, and rotating an active credential still keeps its row

#### Scenario: the problem report follows the active key {#model-access/FR-037/S4}

- **WHEN** `credential_problem/2` is asked about a provider with an active credential beside retired ones
- **THEN** it answers that no problem exists
- **AND** with only retired credentials it names the latest of them and its cause

#### Scenario: the page replaces a revoked key {#model-access/FR-037/S5}

- **WHEN** a member of the organization registers a key for a provider whose key was revoked, or gives the revoked key's row a new secret
- **THEN** an active credential stands beside the revoked one and the notice says what happened
- **AND** a retired key's row offers no replace form while an active key stands for its provider, and no secret appears on the page

### Requirement: `model-access/FR-041` — an invocation its caller halts ends with the harness's own account, within the same bound

A caller that has what it came for MAY halt an invocation from its event callback. The platform SHALL then end the child the way it ends an interrupted one (`model-access/FR-026`): send the harness its interrupt, wait at most the interrupt grace for the terminal event, then close the input channel and wait at most the exit grace, then end the child and everything it started by force. The halt SHALL NOT end the child before its terminal event could be read.

The invocation SHALL answer as halted with the caller's reason and every event the harness wrote, the terminal event included, so that the turn is metered from that event (`model-access/FR-026`, `metering/FR-022`). The caller's callback SHALL NOT be called again after it halted: events that arrive while the child is ending are recorded in the turn and not delivered.

A caller that halts SHALL be answered within the interrupt grace plus the exit grace, whatever the child does.

Why: a halted turn ended by killing the port leaves an `:unmeterable` row for work the harness had accounted for by the time it was told to stop.

#### Scenario: a halted turn is metered from the harness's terminal event {#model-access/FR-041/S1}

- **WHEN** a caller halts an invocation at its goal and the harness answers the interrupt with its terminal event carrying usage
- **THEN** the invocation answers as halted with that terminal event among its events
- **AND** the turn's consumption is recorded from it, with no row marked as not measurable and no accounting gap

#### Scenario: a child that does not answer a halt is ended within the graces {#model-access/FR-041/S2}

- **WHEN** a caller halts an invocation and the child writes no terminal event and does not exit
- **THEN** the invocation answers as halted within the interrupt grace plus the exit grace, plus a small margin
- **AND** the turn is recorded as one consumption row marked as not measurable, with no accounting gap, and nothing the child started is still running

#### Scenario: the caller is called once after it halts {#model-access/FR-041/S3}

- **WHEN** a caller halts an invocation and the child writes further events before it ends
- **THEN** the caller's callback is not called for any event after the one it halted on

### Requirement: `model-access/FR-042` — model access names no product module

Model access SHALL NOT reference a module of a product or the shell
(`Axonn.Build`, `Axonn.Design`, `Axonn.Studio`, `Axonn.Release`). It is a
framework service every product uses to reach a model; a product reaches it
by naming it, and model access reaches a product only through a value passed
into it. Work that serves one product, such as placing a generated picture
on a design's canvas element, belongs to that product. A string helper with
no product meaning belongs below both.

The rule is measured on the source the way `platform/FR-001` measures it,
and it holds for every framework node, not model access alone. The build
SHALL fail when a framework node gains a reference to a product or shell
node, naming the edge and its count. Regenerating the domain-graph baseline
SHALL NOT admit one, because a test names those edges as absent
independently of the baseline.

#### Scenario: no framework node references a product node {#model-access/FR-042/S1}
- **WHEN** the domain reference graph of `apps/axonn/lib/axonn` is measured
- **THEN** no node in L2 has an outbound reference to a node in L3
- **AND** a reference added from any of them fails the build with the edge named, even after the baseline is regenerated

### Requirement: `model-access/FR-043` — ModelAccess is a package that depends on no app

`Lagrange.ModelAccess` and every module under it SHALL be compiled from
`packages/lagrange_model_access` as the application `:lagrange_model_access`,
which SHALL depend on no umbrella app.

#### Scenario: ModelAccess's modules belong to its package {#model-access/FR-043/S1}
- **WHEN** the modules of the application `:lagrange_model_access` are listed
- **THEN** they include `Lagrange.ModelAccess.EngineHarness`, `Lagrange.ModelAccess.EngineModels` and `Lagrange.ModelAccess.Cli`, and the application `:axonn` lists none of them

#### Scenario: the package depends on no app {#model-access/FR-043/S2}
- **WHEN** the applications `:lagrange_model_access` depends on are read
- **THEN** none of `:axonn`, `:axonn_web` or `:axonn_admin` is among them, and `:lagrange_engine` and `:lagrange_platform` are

### Requirement: `model-access/FR-044` — the host binds the engine's model ports to ModelAccess

The host's configuration SHALL bind the engine's `harness` and `models`
ports to `Lagrange.ModelAccess.EngineHarness` and
`Lagrange.ModelAccess.EngineModels` outside the test environment; neither
package SHALL name the other's binding.

#### Scenario: production binds the adapters {#model-access/FR-044/S1}
- **WHEN** the `:prod` configuration is evaluated
- **THEN** the engine's `harness` port is `Lagrange.ModelAccess.EngineHarness` and its `models` port is `Lagrange.ModelAccess.EngineModels`

### Requirement: `model-access/FR-050` — the `:api` kind runs the agent loop in the platform, with the same tools

An invocation bound to `:api` SHALL run its tool loop in the platform over a
provider's messages API. It SHALL be offered the same tools a `:delegated_cli`
invocation of the same profile is offered. File, search and shell tools SHALL
execute inside the run's sandbox with the same grants, and the engine's MCP
tools SHALL be called through the same server. It SHALL report through
`Lagrange.Engine.Harness` the same events, outcomes, interruption and
cancellation semantics as the delegated CLI, so the engine cannot tell which
kind ran. Each model call SHALL be recorded with its model, prompt version,
measured tokens and cost.

#### Scenario: one profile, either kind, the same tool set {#model-access/FR-050/S1}

- **GIVEN** a profile with a narrowed tool set
- **WHEN** it is launched once per kind
- **THEN** both invocations are offered exactly the same tool names

#### Scenario: a shell tool runs confined {#model-access/FR-050/S2}

- **GIVEN** an `:api` invocation in a sandbox that denies a path
- **WHEN** the model calls the shell tool to read that path
- **THEN** the tool returns the sandbox's denial as its result, and the loop continues

#### Scenario: a file tool acts on the whole file {#model-access/FR-050/S5}

- **GIVEN** a file larger than the output a tool result may carry
- **WHEN** the model edits it, reads past that size, or globs a tree whose listing is larger
- **THEN** the edit keeps every other byte, the read returns the lines asked for, and the glob sees every file
- **AND** a file over the limit is refused and left unchanged, never edited in part

#### Scenario: every model call is traced {#model-access/FR-050/S3}

- **WHEN** an `:api` invocation makes three model calls
- **THEN** three call records exist, each with model, prompt version, input and output tokens and cost

#### Scenario: cancellation ends the loop within the bound {#model-access/FR-050/S4}

- **WHEN** an `:api` invocation is cancelled during a tool call
- **THEN** it ends with outcome `:cancelled` within the same bound as `model-access/FR-026`

### Requirement: `model-access/FR-051` — a tier binding names the backend kind

A tier binding SHALL name a backend kind next to its model. A launch SHALL use
the bound kind, and nothing else SHALL choose it. A binding to a kind that is
unavailable on the node SHALL be reported as unavailability before capacity is
consumed (`015-FR-003`), naming the kind.

#### Scenario: the binding decides the kind {#model-access/FR-051/S1}

- **GIVEN** the `fast` tier bound to `:api` and the `deep` tier to `:delegated_cli`
- **WHEN** one stage of each tier launches
- **THEN** each launch records the kind its tier names

#### Scenario: an unavailable kind is reported before launch {#model-access/FR-051/S2}

- **GIVEN** a tier bound to `:api` with no provider credential configured
- **WHEN** a stage of that tier is admitted
- **THEN** an `Availability` naming `:api` with reason `:unauthenticated` is returned, and no process starts

### Requirement: `model-access/FR-052` — one ledger for every way out

Agent invocations of either kind, generation calls and the application gateway
SHALL record consumption in one shape, report availability as
`Backend.Availability` and refusal as `Backend.Refusal`, and name a row of the
guarantee table as their backend. No consumption record SHALL name a backend
the table does not declare.

#### Scenario: the gateway names a declared backend {#model-access/FR-052/S1}

- **WHEN** a generated app's model call is recorded
- **THEN** its consumption record names `:api`, which `kinds/0` declares

#### Scenario: no record names an undeclared backend {#model-access/FR-052/S2}

- **WHEN** every module that writes a consumption record is searched for the backend it names
- **THEN** each names a row of the guarantee table

### Requirement: `model-access/FR-045` — a media provider is a library behind one asynchronous behaviour

Every media provider SHALL implement one behaviour, with these operations:

- estimate a request's cost;
- submit a job;
- read a job's status;
- cancel a job;
- verify and parse the provider's webhook;
- fetch a job's result.

Each provider SHALL declare the operations it offers per modality, and a
request for an operation it does not declare SHALL be refused before it
is sent. A provider that answers at once SHALL answer `submit` with the
result. A
provider module SHALL NOT depend on any Axonn application module, and
SHALL take its credential as an argument, never from the environment. Each
provider SHALL name its endpoint in one module. A fake provider SHALL
complete, fail or time out a job on command, and SHALL pass the same
behaviour tests as every real provider.

#### Scenario: the fake passes the shared behaviour tests {#model-access/FR-045/S1}
- **WHEN** the behaviour's shared test suite runs against the fake and against each real provider with recorded responses
- **THEN** all pass the same cases: submit, status, completion, failure, cancel, webhook verification and a refused signature

#### Scenario: a provider compiles without Axonn {#model-access/FR-045/S2}
- **WHEN** the media package is compiled on its own
- **THEN** it compiles with no Axonn application on the path

### Requirement: `model-access/FR-046` — one gateway routes every media modality, and a modality without a credential is absent

Every media request SHALL go through one gateway. The gateway SHALL take
the modality (image, video, speech, avatar or transcription, which is
speech to text and returns the text, with word timings where the
provider reports them), the operation (`generate`,
`remove_background` or `transcribe`), the tenant and the request, and
route it to the provider the tenant's profile names for that modality.
The image calls of `model-access/FR-036` SHALL go through it, with their
outcomes unchanged.

A modality with no configured credential SHALL be absent:

- its tools are offered to no agent;
- every control that would use it says the modality is not configured on
  this deployment;
- a run completes without it, where its flow allows.

A missing credential, a refusal, a safety block and an unreachable provider
SHALL each reach the caller as a sentence it can act on.

#### Scenario: an unconfigured modality is not offered {#model-access/FR-046/S1}
- **WHEN** video has no credential and image does
- **THEN** a run's tools list `generate_image` and not `generate_video`, and the shell's video control says video is not configured

#### Scenario: images keep their behaviour through the gateway {#model-access/FR-046/S2}
- **WHEN** the image calls of `model-access/FR-036` run through the gateway
- **THEN** each of FR-036's scenarios gives the same outcome as before

#### Scenario: a request names its operation {#model-access/FR-046/S3}
- **WHEN** a request for the image operation `remove_background` goes to a provider that declares only `generate`, and a request for `transcribe` goes to a configured transcription provider
- **THEN** the first is refused before it is sent, and the second returns its text, with word timings when the provider reports them

### Requirement: `model-access/FR-047` — a media job is recorded, and its webhook completes it once

Each submitted request SHALL be recorded as a job of its tenant, holding:

- its modality, operation and provider;
- the provider's job reference;
- its status;
- its estimate and its actual cost;
- the run and step that asked for it, if any.

A provider's webhook SHALL be received as an inbound source the product
declares (`webhooks/FR-004`), and SHALL be verified by that provider's
module before anything is read from it. An unverified call SHALL be refused and logged,
changing nothing. A verified webhook SHALL update its job. If the job
belongs to a run, the gateway SHALL send the run the signal for that job
(`agents/FR-480`). A webhook for an unknown or finished job SHALL be
acknowledged and ignored. A job whose webhook does not arrive SHALL be
completed by polling its status.

#### Scenario: a forged webhook changes nothing {#model-access/FR-047/S1}
- **WHEN** a webhook for a pending job arrives with a bad signature
- **THEN** it is refused, the job stays pending, and the refusal is logged with the provider

#### Scenario: a duplicate webhook completes the job once {#model-access/FR-047/S2}
- **WHEN** the same verified completion arrives twice
- **THEN** the job completes once, its result is stored once, and the run receives one signal

### Requirement: `model-access/FR-048` — a provider reads inputs by short-lived URL, and results stream into assets

An input a provider must fetch SHALL be given to it as a presigned read of
that one object (`assets/FR-005`), issued by the gateway alone and valid
for at most 15 minutes. No other module SHALL issue one. A result SHALL be
streamed from the provider into an asset of the job's tenant
(`assets/FR-015`), and SHALL NOT be held whole in memory. The asset SHALL
record the job that produced it.

#### Scenario: a large result streams into an asset {#model-access/FR-048/S1}
- **WHEN** the fake provider completes a job with a 500 MB result
- **THEN** the result is stored as an asset of the job's tenant, recording the job, and the gateway's process memory stays under a fixed bound

### Requirement: `model-access/FR-049` — a media call's cost is known before submit and settled from the provider's count

Before submitting, the gateway SHALL price the request with the provider's
estimate, in the platform's cost units. A run SHALL reserve that estimate
before the job is submitted, as it reserves any call. When the job ends,
the cost SHALL be settled from the provider's own reported usage, and
metered under its modality, as `metering/FR-027` meters images. A job that
fails or is cancelled SHALL release its reservation and be metered only
for what the provider reports it charged.

#### Scenario: a failed job releases its reservation {#model-access/FR-049/S1}
- **WHEN** a run submits a video job that the fake provider fails and reports no charge for
- **THEN** the run's reservation for it is released, nothing is metered, and the run's spend is unchanged

### Requirement: `model-access/FR-054` — a grant expires

A grant SHALL carry the time it was made, and a periodic sweep SHALL revoke
each grant older than a day with its counters,
so a crash that skips the revoke leaves no grant behind for long.

#### Scenario: an expired grant is revoked by the sweep {#model-access/FR-054/S1}
- **WHEN** a grant is older than its lifetime and the sweep runs
- **THEN** the token no longer resolves and its spend counters are gone, and a younger grant stays

### Requirement: `model-access/FR-055` — a media result its caller keeps is still metered

A media request whose caller keeps the result, storing no asset, SHALL be
recorded as a job and metered from the provider's reported cost exactly as
a stored result is, except where the caller meters the call itself
(`metering/FR-027`).

#### Scenario: a kept transcription is metered with no asset {#model-access/FR-055/S1}
- **WHEN** a transcription is requested with its result kept by the caller
- **THEN** the job completes with no asset, and one consumption record carries the provider's reported audio seconds and their priced cost

#### Scenario: an image call is not metered twice {#model-access/FR-055/S2}
- **WHEN** the image calls of `model-access/FR-036` keep their own result and metering
- **THEN** each is metered once, as before

### Requirement: `model-access/FR-056` — OpenAI transcribes speech at once, as text

The OpenAI provider SHALL serve the transcription modality's `transcribe`
operation synchronously, answering `submit` with the text. It SHALL send
the audio in the format and media type it was recorded in, and SHALL accept
at least WebM, Ogg, MP4, M4A and WAV audio. It SHALL use the model its
options name, `gpt-4o-mini-transcribe` by default, and SHALL pass a request's
hint as the model's prompt. It SHALL report its cost as the seconds of audio
sent, and SHALL return no word timings. An invalid credential, an audio file
over the provider's size limit, a rate limit and an unreachable provider
SHALL each be a distinct outcome.

#### Scenario: a recorded clip comes back as text {#model-access/FR-056/S1}
- **WHEN** a 12-second `audio/webm` clip is submitted with the recorded response for it
- **THEN** `submit` answers done with its text, `words: []`, and a reported cost of 12 audio seconds

#### Scenario: Safari's recording is sent as it is {#model-access/FR-056/S2}
- **WHEN** an `audio/mp4` clip is submitted
- **THEN** the request carries it unconverted, with media type `audio/mp4`

#### Scenario: each failure is its own outcome {#model-access/FR-056/S3}
- **WHEN** the provider answers 401, 413 and 429, and when it cannot be reached
- **THEN** each reaches the caller as a different outcome

### Requirement: `model-access/FR-059` — the platform's MCP server takes the product's name

The platform's MCP server and the tool names a model calls SHALL be named by
`Lagrange.Config.product_slug/0`: `mcp__<slug>__<tool>`. A tool name under the old server
`axonn` SHALL still dispatch, so a run in flight when a deploy lands finishes.

#### Scenario: a product's model calls tools under its own name {#model-access/FR-059/S1}
- **WHEN** the configured product is named `Fixture`
- **THEN** the grant names the server `fixture`, and the tool list the API loop offers says `mcp__fixture__say`

#### Scenario: a call under the old server still dispatches {#model-access/FR-059/S2}
- **WHEN** a run in flight calls `mcp__axonn__say`
- **THEN** the call reaches the same platform tool as `mcp__<slug>__say`

### Requirement: `model-access/FR-060` — the `:api` loop caches its prompt

An `:api` request SHALL mark its stable prefix for the provider's prompt cache.

#### Scenario: the second turn of a loop {#model-access/FR-060/S1}
- **WHEN** a loop sends its second request
- **THEN** the request carries a cache breakpoint over the history already sent

### Requirement: `model-access/FR-061` — a transient refusal does not end the loop

An `:api` request SHALL retry a rate limit, an overload or a connection failure before its stream starts, and SHALL NOT retry once any of the stream has arrived.

#### Scenario: a 429 with a retry hint {#model-access/FR-061/S1}
- **WHEN** the provider answers 429 and then 200
- **THEN** the loop continues, having waited as the provider asked

#### Scenario: the stream breaks part way {#model-access/FR-061/S2}
- **WHEN** a stream fails after its first event
- **THEN** the invocation reports the failure and sends no second request

### Requirement: `model-access/FR-062` — an image a tool returns reaches the model

An `:api` tool result SHALL carry its image content to the model as images.

#### Scenario: a platform tool returns an image {#model-access/FR-062/S1}
- **WHEN** a platform tool returns text and an image
- **THEN** the next request's tool result holds both

### Requirement: `model-access/FR-063` — a binding states where its calls are processed, and a deployment states where its data may go

Every provider binding SHALL declare the jurisdiction its calls are
processed in; a binding whose provider takes a region from the environment
SHALL derive the jurisdiction from that region at boot. A region with no
mapping SHALL give the binding no jurisdiction, SHALL NOT stop the boot,
and SHALL be named in a boot warning and by `mix lagrange.doctor`. A
binding without a jurisdiction SHALL NOT resolve for a step while the
deployment declares a residency. A deployment MAY declare a residency:
for each data class, the jurisdictions its data may be sent to. A
deployment with no residency SHALL resolve bindings exactly as before
this requirement.

#### Scenario: a region maps to a jurisdiction {#model-access/FR-063/S1}
- **GIVEN** a Bedrock binding with `AWS_REGION=eu-central-1`
- **WHEN** the platform boots
- **THEN** the binding's jurisdiction is the one that region maps to

#### Scenario: an unmapped region boots with a warning {#model-access/FR-063/S2}
- **GIVEN** a Bedrock binding with `AWS_REGION=ap-northeast-1` and no residency
- **WHEN** the platform boots
- **THEN** the boot completes, one warning names `ap-northeast-1`, and a step resolves to the binding as before

#### Scenario: an unmapped region under a residency {#model-access/FR-063/S3}
- **GIVEN** the binding of S2, another binding in `:eu`, and a residency allowing `:eu` for every class
- **WHEN** a step resolves a binding
- **THEN** it resolves to the `:eu` binding, and never to the binding in `ap-northeast-1`

### Requirement: `model-access/FR-064` — a step sends only the data classes the residency allows, or fails before the call

A model step SHALL declare the data classes it `sends`. An attribute the
product marks `sensitive?` is of class `:personal`. A prompt variable bound
to a classified attribute SHALL render only for a step whose `sends` lists
that class; otherwise rendering SHALL fail naming the variable and the
class. Resolution SHALL keep only bindings whose jurisdiction the
deployment's residency allows for every class the step sends. When none is
left the step SHALL fail with `:no_resident_provider` before any request is
made, and the failure SHALL name the classes and the allowed jurisdictions.

#### Scenario: personal data stays in the country {#model-access/FR-064/S1}
- **GIVEN** a deployment whose residency allows `:personal` only in `:ru`, and bindings in `:us` and `:ru`
- **WHEN** a step that sends `:personal` resolves
- **THEN** it binds the `:ru` binding

#### Scenario: no resident binding, no call {#model-access/FR-064/S2}
- **GIVEN** the same residency and only a `:us` binding
- **WHEN** the step runs
- **THEN** it fails with `:no_resident_provider` and no request reaches any provider

#### Scenario: an undeclared class does not render {#model-access/FR-064/S3}
- **WHEN** a step that declares `sends: []` renders a prompt using a counterparty's phone, marked `sensitive?`
- **THEN** rendering fails naming the variable and `:personal`

### Requirement: `model-access/FR-065` — an in-region model is bound through an adapter with its own guarantee row

An `Api.Provider` implementation for an OpenAI-compatible chat API SHALL
let a deployment bind a model served in a chosen jurisdiction, with its
base URL and key from the environment. Its usage SHALL be metered in the
same consumption shape as the other providers. Its row in the guarantee
table SHALL state each guarantee it provides. Its catalog model SHALL be
marked as not supporting tool use, and a step that calls tools SHALL NOT
resolve to it.

#### Scenario: a self-hosted model is metered like any other {#model-access/FR-065/S1}
- **GIVEN** a binding to an OpenAI-compatible endpoint in `:ru`
- **WHEN** a step's call returns 1 200 input and 300 output tokens
- **THEN** consumption records them against the tenant in the same shape as an Anthropic call

#### Scenario: a model without tool use keeps a tool step off the adapter {#model-access/FR-065/S2}
- **GIVEN** the adapter's catalog model does not support tool use
- **WHEN** a step that calls tools resolves under a residency that allows only that binding
- **THEN** it fails with `:no_resident_provider` naming the missing tool use

### Requirement: `model-access/FR-070` - a model the catalog does not price still counts against budgets

A call to a model the catalog does not price SHALL be priced from the
per-million-token input and output prices the deployment sets in
`OPENAI_COMPATIBLE_USD_PER_MTOK`. Without them, the call SHALL be
priced at the highest input and output prices in the catalog, and the
turn SHALL be marked `cost_estimated`. That price SHALL count toward
`max_budget_usd` and every spending bound of a run as any priced call does. Metered
token counts SHALL stay the call's real counts.

#### Scenario: a price set by the deployment {#model-access/FR-070/S1}
- **GIVEN** `OPENAI_COMPATIBLE_USD_PER_MTOK=0.5,1.5` and a call to the adapter's model that returns 1 000 000 input and 1 000 000 output tokens
- **WHEN** the turn is emitted
- **THEN** its `cost_usd` is 2.0 and it is not marked `cost_estimated`

#### Scenario: no price set, the call still costs {#model-access/FR-070/S2}
- **GIVEN** no `OPENAI_COMPATIBLE_USD_PER_MTOK`, and a call to the adapter's model that returns 1 000 000 input and 1 000 000 output tokens
- **WHEN** the turn is emitted
- **THEN** its `cost_usd` is the catalog's highest input price plus its highest output price, it is marked `cost_estimated`, the step's `total_cost_usd` includes it, and the metered tokens are the adapter's counts

#### Scenario: a budget sees the estimate {#model-access/FR-070/S3}
- **GIVEN** no `OPENAI_COMPATIBLE_USD_PER_MTOK`, and a run whose spending bound is below the price of one estimated call
- **WHEN** a step of the run calls the adapter's model twice
- **THEN** the run stops on its spending bound after the first call, and the second call is not made

### Requirement: `model-access/FR-071` - a malformed price for unpriced models is warned at boot

When `OPENAI_COMPATIBLE_USD_PER_MTOK` is set but does not hold two non-negative numbers, the boot checks SHALL answer a warning that names the variable, the expected shape and that calls to unpriced models will be estimated. An unset variable SHALL NOT warn.

#### Scenario: a malformed value {#model-access/FR-071/S1}
- **GIVEN** `OPENAI_COMPATIBLE_USD_PER_MTOK` set to `0,5;1,5`
- **WHEN** the doctor runs
- **THEN** it prints a `warn` line naming the variable and the shape `<input>,<output>`, and the release still boots

#### Scenario: unset {#model-access/FR-071/S2}
- **GIVEN** the variable is unset
- **WHEN** the doctor runs
- **THEN** no line names the variable

### Requirement: `model-access/FR-072` - an estimated price is told

A call priced by estimate SHALL emit `[:lagrange, :model_access, :price, :estimated]` with the model and the price, and the first such call for a model on a node SHALL log a warning naming the model and the variable that would price it.

#### Scenario: two calls to one unpriced model {#model-access/FR-072/S1}
- **GIVEN** no deployment price and a model the catalog does not price
- **WHEN** two calls to that model complete
- **THEN** the telemetry event fires twice and one warning names the model and `OPENAI_COMPATIBLE_USD_PER_MTOK`

### Requirement: `model-access/FR-078` - the delegated backend launches the CLI of the tier's provider and reads it as one harness

A delegated launch SHALL start the Codex CLI when its tier is bound to
an `:openai` model, and the Claude CLI for every other provider. A
Codex launch SHALL deliver its transcript, tool calls, result text,
usage and funding to the engine in the same event shapes a Claude
launch delivers, and SHALL record `codex_cli` as the harness kind of
the interaction. Usage the Codex CLI does not report SHALL be recorded
as not reported, never as zero.

#### Scenario: an OpenAI tier launches Codex {#model-access/FR-078/S1}
- **GIVEN** the `balanced` tier bound to an `:openai` model in the catalog
- **WHEN** a stage on that tier launches
- **THEN** the child is the Codex CLI with that model, and the interaction records the `codex_cli` kind and the model

#### Scenario: the engine reads a Codex turn like a Claude turn {#model-access/FR-078/S2}
- **GIVEN** a recorded Codex turn that reads a file, calls an engine tool and ends with a final message and token usage
- **WHEN** the stage reads it
- **THEN** the transcript lists both tool calls, the stage's text is the final message, and metering records the input, cached input and output tokens for that model

#### Scenario: a Codex turn with no usage line {#model-access/FR-078/S3}
- **GIVEN** a recorded Codex turn that ends without a usage line
- **WHEN** it is metered
- **THEN** its usage is recorded as not reported with an accounting gap, and no zero-token row is written

#### Scenario: other providers stay on Claude {#model-access/FR-078/S4}
- **WHEN** a stage on a tier bound to an `:anthropic` model launches
- **THEN** the child is the Claude CLI, with the arguments and environment it had before this change

### Requirement: `model-access/FR-079` - the ChatGPT sign-in is a host file, copied per launch and written back when refreshed

The platform SHALL authenticate a Codex launch only from the sign-in
file named by `CODEX_AUTH_FILE`, giving the child a private copy and
never the file's content on a command line or in an environment
variable. When the child leaves a copy refreshed after the host file's,
the platform SHALL write it back to the host file atomically, with no
two launches writing it at once. A missing or unreadable file SHALL be
`:unauthenticated` availability before a slot is claimed.

#### Scenario: a refreshed sign-in is kept {#model-access/FR-079/S1}
- **GIVEN** a host file and a launch whose CLI refreshes its tokens
- **WHEN** the launch ends, successfully or not
- **THEN** the host file holds the refreshed tokens, and the next launch's copy carries them

#### Scenario: two launches refresh at once {#model-access/FR-079/S2}
- **GIVEN** two launches that both leave refreshed copies
- **WHEN** both end at the same moment
- **THEN** the host file holds the copy with the later refresh time, written whole, and neither write is interleaved with the other

#### Scenario: no sign-in on the host {#model-access/FR-079/S3}
- **GIVEN** `CODEX_AUTH_FILE` unset, or naming a file that does not exist
- **WHEN** a stage on a Codex tier is admitted
- **THEN** the backend is reported unavailable with reason `:unauthenticated` before a slot is claimed, and no child starts

#### Scenario: the sign-in stays out of argv and env {#model-access/FR-079/S4}
- **WHEN** a Codex child starts
- **THEN** no argument and no environment variable of the child carries a token from the sign-in file, and the copy is readable only by the platform's user

### Requirement: `model-access/FR-080` - a tier's fallback binding serves when its CLI is signed out or spent

A tier MAY name a fallback binding on the other harness kind. A launch
whose kind is unavailable, or whose CLI refuses it for `:quota` or
`:rate_limit` before its first tool call, SHALL run on the fallback in a
fresh session, and the run SHALL record the kind it asked for, the kind
that served and the reason. A refusal after the first tool call SHALL
leave the stage to its existing retry, which uses the fallback while the
first kind stays refused. A tier with no fallback SHALL behave as
before this change.

#### Scenario: Claude signed out, Codex serves {#model-access/FR-080/S1}
- **GIVEN** `balanced` bound to a Claude model with a Codex fallback, and no Claude credential on the host
- **WHEN** a stage on `balanced` is admitted
- **THEN** it launches the Codex CLI without waiting, and the run records `claude_cli` asked, `codex_cli` served, reason `:unauthenticated`

#### Scenario: a spent subscription before the first tool call {#model-access/FR-080/S2}
- **GIVEN** a recorded Claude turn refused for `:quota` before any tool call, on a tier with a Codex fallback
- **WHEN** the launch is refused
- **THEN** the same prompt runs on the Codex fallback in a fresh session, and the stage sees one result

#### Scenario: refused after work began {#model-access/FR-080/S3}
- **GIVEN** a Codex turn refused for `:rate_limit` after two tool calls, on a tier with a Claude fallback
- **WHEN** the stage retries by its policy
- **THEN** the retry launches the Claude fallback, and the interrupted turn's events are metered

#### Scenario: both kinds unavailable {#model-access/FR-080/S4}
- **GIVEN** neither CLI can authenticate
- **WHEN** a stage is admitted
- **THEN** the run is held as today with `:unauthenticated`, naming both kinds

#### Scenario: no fallback named {#model-access/FR-080/S5}
- **GIVEN** a tier with no fallback and a spent subscription
- **WHEN** a stage on it launches
- **THEN** the launch is refused for `:quota` as before this change, and no other CLI starts

### Requirement: `model-access/FR-081` - a Codex child is confined like a Claude child

A Codex child SHALL run inside the same storage boundary and host
confinement as a Claude child, SHALL reach only the tools and the engine
MCP server its stage is given, SHALL NOT start an MCP server the working
directory or the host user's configuration declares, and SHALL hold
neither an API key nor the other harness's credential in its
environment.

#### Scenario: no credential of the other harness {#model-access/FR-081/S1}
- **GIVEN** `CLAUDE_CODE_OAUTH_TOKEN`, `ANTHROPIC_API_KEY` and `OPENAI_API_KEY` set in the platform's environment
- **WHEN** a Codex child starts
- **THEN** none of them is in the child's environment

#### Scenario: a project's MCP server stays out {#model-access/FR-081/S2}
- **GIVEN** a workspace and a host `~/.codex/config.toml` that both declare an MCP server
- **WHEN** a Codex child runs there
- **THEN** the recorded turn lists only the engine's tools and starts no declared server

#### Scenario: a write outside the boundary {#model-access/FR-081/S3}
- **WHEN** a Codex child's shell command writes outside its workspace and storage path
- **THEN** the write is denied by the host confinement and the turn goes on

### Requirement: `model-access/FR-082` - one table holds each model's family, efforts, prices and limit window

The library-layer package `lagrange_models`, with no runtime dependencies, SHALL hold `Lagrange.Models`. Its table SHALL have one row per model id, and each row SHALL give:
- `family`;
- `aliases`: the CLI aliases that resolve to it;
- `efforts`: the effort levels it accepts;
- `prices`: list prices in USD per million tokens for `input`, `output`, `cache_read`, `cache_write_5m` and `cache_write_1h`.

A row MAY add `above: N` with the prices beyond N context tokens, and `fast` prices. An alias SHALL resolve to exactly one row. Each family SHALL name its weekly-limit window as the rate-limit type that names it, such as `seven_day_opus`. The table SHALL name one reference family for token-class shares. `Lagrange.Models` SHALL answer the following, and SHALL answer `:unknown` for an id, alias or type it does not hold:
- `row/1`, by full id, provider id or alias;
- `family/1`, by the same keys;
- `prices/2`, a row's prices at a context size;
- `shares/0`, the reference family's prices as shares of its input price;
- `limit_family/1`, by rate-limit type.

Adding or repricing a model SHALL be a change to the table alone.

#### Scenario: an alias and a full id find the same row {#model-access/FR-082/S1}
- **GIVEN** the shipped table
- **WHEN** `row("opus")` and `row("claude-opus-5-5")` are read
- **THEN** both return the same row, with family `opus` and all five price classes set

#### Scenario: the context step applies above its bound {#model-access/FR-082/S2}
- **GIVEN** a row with `input: 0.10` and `above: 100_000` with `input: 0.50`
- **WHEN** `prices(row, 150_000)` and `prices(row, 50_000)` are read
- **THEN** the first gives input 0.50 and the second 0.10

#### Scenario: an unknown model is unknown, not an error {#model-access/FR-082/S3}
- **GIVEN** the shipped table
- **WHEN** `row("claude-opus-9")` and `limit_family("seven_day_mythic")` are read
- **THEN** both return `:unknown`

#### Scenario: one alias, one row {#model-access/FR-082/S4}
- **GIVEN** the shipped table
- **WHEN** a test collects every alias across rows
- **THEN** no alias appears in two rows

### Requirement: `model-access/FR-083` - the catalog takes efforts and prices from the table

`Lagrange.ModelAccess.Catalog` SHALL read each Claude model's `efforts`, `usd_per_mtok` (`input` and `output`) and `fast_usd_per_mtok` from `Lagrange.Models`, and SHALL keep `providers`, `kind` and `tools?` itself. A catalog model with no row in the table SHALL be unpriced, as `model-access/FR-070` treats it. Every price `Catalog.price/3` returns SHALL equal the price it returned before this requirement, for every catalog model, usage and mode.

#### Scenario: catalog prices are unchanged {#model-access/FR-083/S1}
- **GIVEN** the recorded results of `Catalog.price/3`, taken before the move, for every catalog model with 1000 input and 500 output tokens, fast and not
- **WHEN** `Catalog.price/3` runs after the move
- **THEN** every result equals its recording

#### Scenario: a repriced row reaches the catalog {#model-access/FR-083/S2}
- **GIVEN** a test table where `claude-sonnet-5-5` has `input: 3`
- **WHEN** the catalog prices 1_000_000 input tokens on it
- **THEN** the price is 3 USD

### Requirement: `model-access/FR-066` — the CLI tier reads a spent subscription as a refusal

The `:delegated_cli` tier SHALL classify a `result` event whose answer is
the harness's usage-limit message as refused for `:quota`, with
`retry_after_ms` up to the reset time the message names, or none when it
names none, and SHALL NOT classify it as a success. A rate limit the
harness reports the same way SHALL be refused for `:rate_limit`.

#### Scenario: a limit with a reset time {#model-access/FR-066/S1}
- **WHEN** a recorded `result` event carries the harness's usage-limit message with a reset time
- **THEN** the turn is refused for `:quota`, and `retry_after_ms` runs to that time

#### Scenario: a limit with no reset time {#model-access/FR-066/S2}
- **WHEN** a recorded `result` event carries the usage-limit message with no reset time
- **THEN** the turn is refused for `:quota` with no `retry_after_ms`, not counted a success

## Where the reasoning lives

| Question | Read |
|---|---|
| Why the credential is the only resource here | `Axonn.ModelAccess` moduledoc |
| Why the guarantee table is data rather than prose | `Axonn.ModelAccess.Backend` |
| Why `MuonTrap.Daemon` corrupts the stream | `Axonn.ModelAccess.Cli.Events` |
| Why the placement test exists at all | `credential_placement_test.exs` |

## Declared contract

The declared contract is in [`contract.md`](contract.md), generated by `mix openspec.ash.sync` from the Ash DSL.
