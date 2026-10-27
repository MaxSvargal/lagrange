defmodule Lagrange.ModelAccess.CredentialProblemTest do
  @moduledoc """
  A revoked or expired credential is reported as a credential problem naming
  the provider, not as a run failure.

  Backing text is scenario 5 of User Story 3:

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

  ## A problem is reported, not raised before the run

  `credential_problem/2` tells revoked from expired from never-registered and
  names the provider. A key in any of those states funds nothing: the run goes
  on the platform's credential (`model-access/FR-039/S2`), so the problem is a
  report and never a pre-run unavailability of the run.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [tenant_opts: 2]

  alias Lagrange.ModelAccess
  alias Lagrange.ModelAccess.Backend
  alias Lagrange.ModelAccess.CredentialProblem

  defp register(tenant_ref, opts \\ []) do
    ModelAccess.register_credential!(
      %{
        tenant_ref: tenant_ref,
        provider: Keyword.get(opts, :provider, "anthropic"),
        secret: "fake-key-t060-#{System.unique_integer([:positive])}",
        funding_source: :tenant
      },
      tenant_opts(tenant_ref, :normal_actor)
    )
  end

  setup do
    %{tenant: "tenant-t060-#{System.unique_integer([:positive])}"}
  end

  describe "a credential problem is distinguishable from having no credential (T060) (model-access/FR-007/S1)" do
    @tag subject: "Lagrange.ModelAccess/revoked-credential-reported-revoked-absent"
    test "🔒 a REVOKED credential is reported as revoked, not as absent", ctx do
      cred = register(ctx.tenant)
      ModelAccess.revoke_credential!(cred, tenant_opts(ctx.tenant, :normal_actor))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      assert report.status == :revoked,
             "a revoked credential was not reported as revoked -- the tenant is " <>
               "told to supply a key it already supplied"
    end

    @tag subject: "Lagrange.ModelAccess/expired-credential-reported-expired-revoked"
    test "🔒 an EXPIRED credential is reported as expired, not as revoked", ctx do
      cred = register(ctx.tenant)
      ModelAccess.expire_credential!(cred, tenant_opts(ctx.tenant, :normal_actor))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      assert report.status == :expired,
             "an expired credential was reported as #{inspect(report.status)} -- " <>
               "the two have different remedies, and collapsing them sends the " <>
               "tenant to the wrong one"
    end

    @tag subject: "Lagrange.ModelAccess/credential-never-registered-credential-problem"
    test "🔒 a credential that was NEVER registered is not a credential problem", ctx do
      # ⚠️ The discriminating case, and the reason the whole task exists.
      # Before T060 all three of these answered `:error` from the funding
      # lookup and were indistinguishable.
      assert ModelAccess.credential_problem(ctx.tenant, "anthropic") == :no_credential
    end

    @tag subject: "Lagrange.ModelAccess/active-credential-problem"
    test "🔒 an ACTIVE credential is not a problem at all", ctx do
      # Keeps the check from reporting a problem for every run. Without this,
      # returning `{:credential_problem, _}` unconditionally passes the two
      # tests above and blocks every tenant that has a working key.
      register(ctx.tenant)

      assert ModelAccess.credential_problem(ctx.tenant, "anthropic") == :ok
    end
  end

  describe "the report names the provider (T060) (model-access/FR-007/S1)" do
    @tag subject: "Lagrange.ModelAccess/provider-report-left-caller-remember"
    test "🔒 the provider is on the report, not left for the caller to remember", ctx do
      register(ctx.tenant, provider: "openai")
      |> ModelAccess.revoke_credential!(tenant_opts(ctx.tenant, :normal_actor))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "openai")

      assert report.provider == "openai",
             "the report does not name the provider, which scenario 5 requires " <>
               "by name -- a tenant with keys at three providers is told one of " <>
               "them is broken without being told which"
    end

    @tag subject: "Lagrange.ModelAccess/provider-report-one-asked-about"
    test "🔒 the provider on the report is the one asked about", ctx do
      # ⚠️ Guards a hardcoded provider string, which would satisfy the test
      # above while naming the wrong provider for every other one.
      register(ctx.tenant, provider: "google")
      |> ModelAccess.revoke_credential!(tenant_opts(ctx.tenant, :normal_actor))

      assert {:credential_problem, %{provider: "google"}} =
               ModelAccess.credential_problem(ctx.tenant, "google")
    end

    @tag subject: "Lagrange.ModelAccess/one-provider-revocation-implicate-another"
    test "🔒 one provider's revocation does not implicate another's", ctx do
      # A tenant with a working OpenAI key and a revoked Anthropic one must be
      # told exactly that. Reporting the problem provider-wide would stop work
      # that could have run.
      register(ctx.tenant, provider: "anthropic")
      |> ModelAccess.revoke_credential!(tenant_opts(ctx.tenant, :normal_actor))

      register(ctx.tenant, provider: "openai")

      assert {:credential_problem, %{provider: "anthropic"}} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      assert ModelAccess.credential_problem(ctx.tenant, "openai") == :ok
    end

    @tag subject: "Lagrange.ModelAccess/report-carries-operator-facing-detail"
    test "🔒 the report carries an operator-facing detail naming the provider", ctx do
      register(ctx.tenant, provider: "anthropic")
      |> ModelAccess.expire_credential!(tenant_opts(ctx.tenant, :normal_actor))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      # ⚠️ `is_binary(report.detail)` is NOT asserted: the struct's type makes it
      # compile-time true, so it proves nothing. What is asserted is that the
      # sentence names the provider and the cause, which is what a reader acts on.
      assert report.detail != ""
      assert report.detail =~ "anthropic"
      assert report.detail =~ "expired"
    end

    @tag subject: "Lagrange.ModelAccess/report-carry-secret"
    test "🔒 the report does NOT carry the secret", ctx do
      # `FR-005`. The report crosses into operator-facing messages, which is
      # exactly the surface a secret must never reach.
      secret = "fake-key-t060-sentinel-#{System.unique_integer([:positive])}"

      ModelAccess.register_credential!(
        %{
          tenant_ref: ctx.tenant,
          provider: "anthropic",
          secret: secret,
          funding_source: :tenant
        },
        tenant_opts(ctx.tenant, :normal_actor)
      )
      |> ModelAccess.revoke_credential!(tenant_opts(ctx.tenant, :normal_actor))

      assert {:credential_problem, report} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic")

      refute inspect(report) =~ secret,
             "the credential problem report carries the secret it is reporting on"
    end
  end

  describe "a credential problem is not a run failure (T060) (model-access/FR-007/S1)" do
    @tag subject: "Lagrange.ModelAccess/problem-reported-availability-surface-treats"
    test "🔒 the problem is reported, and no availability surface treats it as the run's", ctx do
      register(ctx.tenant)
      |> ModelAccess.revoke_credential!(tenant_opts(ctx.tenant, :normal_actor))

      assert {:credential_problem, %CredentialProblem{status: :revoked, provider: "anthropic"}} =
               ModelAccess.credential_problem(ctx.tenant, "anthropic"),
             "the credential problem is not reported at all"

      refute Backend.availability().reason == :unauthenticated,
             "the CLI's host availability names :unauthenticated, which it cannot " <>
               "observe without spending"
    end

    @tag subject: "Lagrange.ModelAccess/maps-failure-reason-run-records"
    test "🔒 it maps onto NO failure reason, so no run records it as a defect", ctx do
      register(ctx.tenant)
      |> ModelAccess.revoke_credential!(tenant_opts(ctx.tenant, :normal_actor))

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

    @tag subject: "Lagrange.ModelAccess/active-credential-yields-available-report"
    test "🔒 an active credential yields an AVAILABLE report, so the check is not vacuous", ctx do
      # Without this, reporting everything unavailable satisfies both tests
      # above and no run ever starts.
      register(ctx.tenant)

      assert ModelAccess.credential_problem(ctx.tenant, "anthropic") == :ok
    end
  end
end
