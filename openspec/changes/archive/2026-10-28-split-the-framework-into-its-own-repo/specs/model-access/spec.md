## MODIFIED Requirements

### Requirement: `015-FR-005` — a credential value has nowhere to travel

No caller outside this domain may obtain a credential's secret.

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

### Requirement: `model-access/FR-006` — reads that run unauthorized, and why that is safe

`credential_funding_source/2` and `credential_problem/2` read with `authorize?: false`.

The tenant being asked about is the tenant the call is already being made for, so there is
no scope to borrow — the resolution happens on the control plane before any actor context
exists, the same position as `Lagrange.Metering`'s writes. Neither function returns anything
from which a credential could be reconstructed (`015-FR-005`).

#### Scenario: the unauthorized reads leak nothing {#model-access/FR-006/S1}

- **WHEN** `credential_funding_source/2` or `credential_problem/2` runs with
  `authorize?: false`
- **THEN** the returned value carries no credential value and no credential id
- **AND** the tenant asked about is the tenant the call was made for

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

Evidence: [2026-10-08-keep-platform-text-out-of-the-cli-adapter](../../changes/archive/2026-10-08-keep-platform-text-out-of-the-cli-adapter/specs/model-access/spec.md).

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

#### Scenario: every model call is traced {#model-access/FR-050/S3}

- **WHEN** an `:api` invocation makes three model calls
- **THEN** three call records exist, each with model, prompt version, input and output tokens and cost

#### Scenario: cancellation ends the loop within the bound {#model-access/FR-050/S4}

- **WHEN** an `:api` invocation is cancelled during a tool call
- **THEN** it ends with outcome `:cancelled` within the same bound as `model-access/FR-026`
