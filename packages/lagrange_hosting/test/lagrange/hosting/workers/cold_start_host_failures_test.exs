defmodule Lagrange.Hosting.Workers.ColdStartHostFailuresTest do
  @moduledoc """
  Which `failed` records the repair passes start again: a start refused
  because a host capability was unavailable is the host's, a tenant over its
  own cap is not, and records filed under the tenant's cause before that are
  refiled at boot (`sandbox/FR-302`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.BootRecovery
  alias Lagrange.Hosting.Provision
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker

  @refusal {:capability_unavailable,
            [
              %ExSandbox.Capability{
                name: :filesystem_confinement,
                available?: false,
                detail: "bubblewrap is present but cannot create a namespace"
              }
            ]}

  setup do
    {:ok, stack: Mechanism.install(:healthy, stack: :recording)}
  end

  @tag scenario: "sandbox/FR-302/S1"
  test "a start refused for a host capability is relaunched, one over its own cap is not",
       %{stack: stack} do
    refused = failed(stack, Provision.classify(@refusal))
    capped = failed(stack, Provision.classify(:resource_cap))

    assert ids(ColdStartWorker.host_failures(stack)) == [refused.id]
    {:ok, report} = ColdStartWorker.relaunch_report(false)
    assert report =~ refused.id
    refute report =~ capped.id
  end

  @tag scenario: "sandbox/FR-302/S2"
  test "boot recovery refiles a capability refusal recorded as the tenant's cap", %{stack: stack} do
    misfiled = failed(stack, {:resource_cap, inspect(@refusal)})
    capped = failed(stack, Provision.classify(:resource_cap))

    BootRecovery.run()

    assert ids(ColdStartWorker.host_failures(stack)) == [misfiled.id]
    refiled = Ash.get!(SandboxRecord, misfiled.id, authorize?: false)
    assert refiled.failure_detail == inspect(@refusal)
    assert Ash.get!(SandboxRecord, capped.id, authorize?: false).failure_reason == :resource_cap
  end

  defp failed(stack, {cause, detail}) do
    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: Ash.UUID.generate(),
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        environment_ref: Ash.UUID.generate(),
        template_ref: "conformance-template",
        mechanism: stack
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.update!(%{reason: cause, detail: detail}, action: :mark_failed, authorize?: false)
  end

  defp ids(records), do: records |> Enum.map(& &1.id) |> Enum.sort()
end
