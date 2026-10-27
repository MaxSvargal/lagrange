defmodule Lagrange.Engine.RawStreamDefaultTest do
  @moduledoc """
  Where a run's raw-stream switch comes from.

  Keeping the raw stream writes the child's output to a file verbatim -- prompts, tool
  inputs and tool results, redacted only for credentials. That is why the
  answer is per tenant rather than per node: an operator turning it on for
  their own tenant must not turn it on for everyone's. The run then carries
  its own copy, because the tenant's setting is the default for a *new* run
  and the run's column is the fact the sink and the sweep both read.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: agents-transcript requirement: the raw stream is kept by decision, bounded and swept

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @instruction "add a health endpoint to the gateway"

  describe "the switch's default (agents: 'Keeping the raw undecoded stream is a decision')" do
    @tag subject: "Lagrange.Engine.Run/tenant-run-created-without-mentioning"
    @tag given: [:tenant]
    test "a tenant and a run created without mentioning it read false", %{tenant: tenant} do
      refute tenant.capture_raw_stream_by_default?
      refute admit(tenant).capture_raw_stream?
    end

    @tag subject: "Lagrange.Engine.Run/run-admitted-under-tenant-default-has"
    test "a run admitted under a tenant with the default on has it on" do
      tenant = with_stream_default(Generators.Tenancy.active_tenant(), true)

      assert admit(tenant).capture_raw_stream?
    end

    @tag subject: "Lagrange.Engine.Run/run-admitted-under-tenant-default-off-has"
    test "a run admitted under a tenant with the default off has it off" do
      tenant = with_stream_default(Generators.Tenancy.active_tenant(), false)

      refute admit(tenant).capture_raw_stream?
    end

    # ⚠️ The switch is not in `:admit`'s `accept` list, so a caller cannot ask
    # for the raw stream on a tenant that did not turn it on -- the request is refused
    # rather than quietly ignored, which is what stops a client library from
    # believing it opted a run in.
    @tag subject: "Lagrange.Engine.Run/caller-cannot-turn-stream-tenant"
    @tag given: [:tenant]
    test "a caller cannot turn the raw stream on for a tenant that did not", %{tenant: tenant} do
      assert_raise Ash.Error.Invalid, ~r/raw_stream\?/, fn ->
        admit(tenant, %{capture_raw_stream?: true})
      end
    end
  end

  describe "which kept streams have expired" do
    # ⚠️ Runs platform-wide and outside any tenant context, the way the
    # `:abandoned` sweep does: a sweep that can only see one tenant is a sweep
    # that silently keeps every other tenant's stream.
    @tag subject: "Lagrange.Engine.Run/only-streams-older-than-cutoff"
    test "only streams older than the cutoff, and only ones that were kept" do
      tenant = with_stream_default(Generators.Tenancy.active_tenant(), true)

      expired = tenant |> admit() |> aged_days(8)
      fresh = tenant |> admit() |> aged_days(1)
      never_kept = tenant |> admit() |> aged_days(8) |> uncaptured()

      cutoff = DateTime.add(DateTime.utc_now(), -7, :day)

      found =
        cutoff
        |> Engine.list_runs_with_expired_capture!(authorize?: false)
        |> Enum.map(& &1.id)

      assert expired.id in found
      refute fresh.id in found
      refute never_kept.id in found
    end
  end

  # No action accepts this attribute -- nothing in this change gives an
  # operator a way to set it, so the test writes the column the way the
  # eventual settings surface will have to.
  defp with_stream_default(tenant, value) do
    {1, _} =
      Lagrange.Platform.TestRepo.update_all(
        Ecto.Query.from(t in Lagrange.Tenancy.Tenant, where: t.id == ^tenant.id),
        set: [capture_raw_stream_by_default?: value]
      )

    %{tenant | capture_raw_stream_by_default?: value}
  end

  defp admit(tenant, extra \\ %{}) do
    scope = scope_for(tenant.id)

    project =
      Generators.Projects.project(
        owner_ref: tenant.id,
        name: "raw-stream-#{System.unique_integer([:positive])}"
      )

    thread =
      Engine.open_thread!(
        tenant.id,
        project.id,
        %{title: "raw-stream-#{System.unique_integer([:positive])}"},
        scope: scope
      )

    Engine.admit_run!(
      Map.merge(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :shout,
          instruction: @instruction,
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        extra
      ),
      scope: scope
    )
  end

  # The sweep ages a run on its creation, so a test names the boundary by
  # moving the row rather than by waiting seven days.
  defp aged_days(run, days),
    do: Generators.Engine.created_at(run, DateTime.add(DateTime.utc_now(), -days, :day))

  defp uncaptured(run) do
    {1, _} =
      Lagrange.Platform.TestRepo.update_all(
        Ecto.Query.from(r in Lagrange.Engine.Run, where: r.id == ^run.id),
        set: [capture_raw_stream?: false]
      )

    run
  end
end
