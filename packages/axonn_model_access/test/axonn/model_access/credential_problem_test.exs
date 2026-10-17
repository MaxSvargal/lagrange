defmodule Axonn.ModelAccess.CredentialProblemTest do
  @moduledoc """
  A revoked or expired credential is reported as a credential problem naming
  the provider, not as a run failure.

  Backing text is acceptance scenario 5 of User Story 3 (`spec.md:181-183`),
  which T060 does not cite:

  > **Given** a tenant-supplied credential that is revoked or expired, **When**
  > a run is started, **Then** the failure is reported as a credential problem
  > naming the provider, not as a run failure.

  ## ⚠️ "When a run is STARTED" — this is a pre-run check

  So it is `FR-003`'s `Availability` shape, reported *before* capacity is
  consumed, and **not** T059's `Refusal` shape, which describes a provider
  refusing mid-run after capacity is already committed. The two are kept apart
  deliberately: a revoked credential is knowable without spending anything, and
  reporting it as a mid-run refusal would mark it retriable when retrying it
  can never succeed.

  ## ⚠️ What was already covered, and why it is not this

  `credential_test.exs` has a `🔒 revoked and expired are distinguishable
  ` block. That asserts the two **statuses differ on the row** — real,
  and necessary, but it is a fact about storage. It says nothing about a run
  start reporting anything, and it passes unchanged while no caller can tell a
  revoked credential from one that was never registered.

  ## ⚠️ The gap this closes, MEASURED

  `funding_for` filters `status == :active`, so the funding lookup through it
  answered `:error` for all three of these:

      revoked credential      => :error
      expired credential      => :error
      never registered at all => :error

  Three different situations, one answer. A tenant whose key was revoked and a
  tenant that never supplied one get the same report, and their remedies are
  not the same.

  ## ⚠️ The pre-run half of scenario 5 is UNMET as of D106

  Everything above about `FR-003`'s `Availability` shape described how this
  file used to close scenario 5, and it no longer does. The `:direct_api`
  backend was removed ("LLM call by API is banned"), and it was the only
  backend that consumed a tenant's registered credential;
  `ModelAccess.credential_availability/1` went with it rather than being
  repointed at `:delegated_cli`, because the harness authenticates itself and a
  revoked row in this table does not stop it launching.

  What survives is the DISCRIMINATION -- `credential_problem/2` still tells
  revoked from expired from never-registered, and still names the provider.
  What is gone is the report reaching a run *before* it starts: an unusable
  credential is now discovered mid-run and routed through `FR-007` as a
  provider refusal, after the capacity `FR-003` says must not be spent has been
  spent. The two tests under "a credential problem is not a run failure" carry
  the `WAS / LOST / NOW` note for that, and pin the absence so that rebuilding
  the pre-run report fails here and forces the real assertion to be written.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.ModelAccess
  alias Axonn.ModelAccess.Backend
  alias Axonn.ModelAccess.CredentialProblem
  alias Axonn.TestSupport.Generators

  defp tenant_scope(tenant_ref) do
    [actor: Generators.Accounts.normal_actor(), context: %{tenant_id: tenant_ref}]
  end

  defp register(tenant_ref, opts \\ []) do
    ModelAccess.register_credential!(
      %{
        tenant_ref: tenant_ref,
        provider: Keyword.get(opts, :provider, "anthropic"),
        secret: "sk-ant-t060-#{System.unique_integer([:positive])}",
        funding_source: :tenant
      },
      tenant_scope(tenant_ref)
    )
  end

  setup do
    %{tenant: "tenant-t060-#{System.unique_integer([:positive])}"}
  end

  describe "a credential problem is distinguishable from having no credential (T060) (model-access/FR-007/S1)" do
    test "🔒 a REVOKED credential is reported as revoked, not as absent", ctx do
      cred = register(ctx.tenant)
      ModelAccess.revoke_credential!(cred, tenant_scope(ctx.tenant))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      assert report.status == :revoked,
             "a revoked credential was not reported as revoked -- the tenant is " <>
               "told to supply a key it already supplied"
    end

    test "🔒 an EXPIRED credential is reported as expired, not as revoked", ctx do
      cred = register(ctx.tenant)
      ModelAccess.expire_credential!(cred, tenant_scope(ctx.tenant))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      assert report.status == :expired,
             "an expired credential was reported as #{inspect(report.status)} -- " <>
               "the two have different remedies, and collapsing them sends the " <>
               "tenant to the wrong one"
    end

    test "🔒 a credential that was NEVER registered is not a credential problem", ctx do
      # ⚠️ The discriminating case, and the reason the whole task exists.
      # Before T060 all three of these answered `:error` from the funding
      # lookup and were indistinguishable.
      assert ModelAccess.credential_problem(ctx.tenant, "anthropic") == :no_credential
    end

    test "🔒 an ACTIVE credential is not a problem at all", ctx do
      # Keeps the check from reporting a problem for every run. Without this,
      # returning `{:credential_problem, _}` unconditionally passes the two
      # tests above and blocks every tenant that has a working key.
      register(ctx.tenant)

      assert ModelAccess.credential_problem(ctx.tenant, "anthropic") == :ok
    end
  end

  describe "the report names the provider (T060) (model-access/FR-007/S1)" do
    test "🔒 the provider is on the report, not left for the caller to remember", ctx do
      register(ctx.tenant, provider: "openai")
      |> ModelAccess.revoke_credential!(tenant_scope(ctx.tenant))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "openai")

      assert report.provider == "openai",
             "the report does not name the provider, which scenario 5 requires " <>
               "by name -- a tenant with keys at three providers is told one of " <>
               "them is broken without being told which"
    end

    test "🔒 the provider on the report is the one asked about", ctx do
      # ⚠️ Guards a hardcoded provider string, which would satisfy the test
      # above while naming the wrong provider for every other one.
      register(ctx.tenant, provider: "google")
      |> ModelAccess.revoke_credential!(tenant_scope(ctx.tenant))

      assert {:credential_problem, %{provider: "google"}} =
               ModelAccess.credential_problem(ctx.tenant, "google")
    end

    test "🔒 one provider's revocation does not implicate another's", ctx do
      # A tenant with a working OpenAI key and a revoked Anthropic one must be
      # told exactly that. Reporting the problem provider-wide would stop work
      # that could have run.
      register(ctx.tenant, provider: "anthropic")
      |> ModelAccess.revoke_credential!(tenant_scope(ctx.tenant))

      register(ctx.tenant, provider: "openai")

      assert {:credential_problem, %{provider: "anthropic"}} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      assert ModelAccess.credential_problem(ctx.tenant, "openai") == :ok
    end

    test "🔒 the report carries an operator-facing detail naming the provider", ctx do
      register(ctx.tenant, provider: "anthropic")
      |> ModelAccess.expire_credential!(tenant_scope(ctx.tenant))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      # ⚠️ `is_binary(report.detail)` is NOT asserted: the struct's type makes it
      # compile-time true, so it proves nothing. What is asserted is that the
      # sentence names the provider and the cause, which is what a reader acts on.
      assert report.detail != ""
      assert report.detail =~ "anthropic"
      assert report.detail =~ "expired"
    end

    test "🔒 the report does NOT carry the secret", ctx do
      # `FR-005`. The report crosses into operator-facing messages, which is
      # exactly the surface a secret must never reach.
      secret = "sk-ant-t060-sentinel-#{System.unique_integer([:positive])}"

      ModelAccess.register_credential!(
        %{
          tenant_ref: ctx.tenant,
          provider: "anthropic",
          secret: secret,
          funding_source: :tenant
        },
        tenant_scope(ctx.tenant)
      )
      |> ModelAccess.revoke_credential!(tenant_scope(ctx.tenant))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      refute inspect(report) =~ secret,
             "the credential problem report carries the secret it is reporting on"
    end
  end

  describe "a credential problem is not a run failure (T060) (model-access/FR-007/S1)" do
    test "🔒 the problem is reported -- but NOT any more before capacity is consumed", ctx do
      # LOST: the `:direct_api` backend was removed ("LLM call by API is
      # banned"), and it was the only backend that consumed a tenant's
      # registered credential. `credential_availability/1` was DELETED rather
      # than repointed, because `unavailable(:delegated_cli, :unauthenticated,
      # _)` would state something false -- the harness authenticates itself,
      # and a revoked row in this table does not stop it launching. So
      # scenario 5's pre-run half is UNMET, not relocated: an unusable
      # credential is now discovered mid-run and routed through `FR-007` as a
      # provider refusal, i.e. after the capacity `FR-003` says must not be
      # spent has already been spent. `Backend.availability/0`'s own
      # moduledoc says why it refuses to guess at authentication.
      #
      # NOW: two true things, and neither of them is the lost one. The problem
      # is still REPORTED, naming the provider and the cause; and the only
      # surviving pre-run availability surface is asserted to be blind to it,
      # so the gap is pinned in a test rather than left to be rediscovered.
      register(ctx.tenant)
      |> ModelAccess.revoke_credential!(tenant_scope(ctx.tenant))

      assert {:credential_problem, %CredentialProblem{status: :revoked, provider: "anthropic"}} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic"),
             "the credential problem is not reported at all, which is weaker still " <>
               "than losing the pre-run report"

      # The pre-run surface that still exists. It decides `:absent` only, and
      # cannot name an authentication problem -- which is exactly the loss.
      refute Backend.availability().reason == :unauthenticated,
             "a pre-run availability report now names :unauthenticated. If a " <>
               "backend has regained the ability to say so before a run starts, " <>
               "scenario 5's pre-run half is meetable again -- assert it here " <>
               "properly (revoked credential => unavailable/:unauthenticated) " <>
               "instead of this refutation."

      # ⚠️ The absence of the mapping, asserted so that rebuilding it fails
      # loudly here and forces the real assertion above to be written. Same
      # shape as `credential_leak_test.exs`'s run-history test: NOT
      # DEMONSTRATED recorded as a third outcome, not as a pass.
      assert Code.ensure_loaded?(ModelAccess)

      refute function_exported?(ModelAccess, :credential_availability, 1),
             "`credential_availability/1` exists again, so a credential problem " <>
               "IS convertible into a pre-run `Backend.Availability` -- replace " <>
               "this refutation with scenario 5's original assertion."
    end

    test "🔒 it maps onto NO failure reason, so no run records it as a defect", ctx do
      # LOST: `credential_availability/1` is gone with the `:direct_api`
      # backend (see the test above), so the positive half cannot be an
      # `Availability`, and nothing turns this report into anything a run
      # consults before it starts.
      #
      # NOW: the pairing survives with a weaker positive -- `credential_problem/2`
      # itself reports the problem, and reports it as a credential problem
      # rather than as a retriable provider refusal. What is not asserted
      # anywhere is that the statement reaches a RUN, before or after.
      register(ctx.tenant)
      |> ModelAccess.revoke_credential!(tenant_scope(ctx.tenant))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic"),
             "the positive half: total loss must not satisfy the refutation below"

      refute Backend.refusal?(report),
             "a revoked credential classified as a provider refusal would be " <>
               "marked retriable, and retrying it can never succeed"

      # ⚠️ NOT asserted: that the report carries no `failure_reason` field.
      # `%CredentialProblem{}` has three enforced keys and no others, so the
      # struct's own type makes such a check compile-time true -- the same
      # vacuity this file rejects for `is_binary(report.detail)` above.
    end

    test "🔒 an active credential yields an AVAILABLE report, so the check is not vacuous", ctx do
      # Without this, reporting everything unavailable satisfies both tests
      # above and no run ever starts.
      register(ctx.tenant)

      assert ModelAccess.credential_problem(ctx.tenant, "anthropic") == :ok
    end
  end
end
