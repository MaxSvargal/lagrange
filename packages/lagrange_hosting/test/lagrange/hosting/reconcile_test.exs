defmodule Lagrange.Hosting.ReconcileTest do
  @moduledoc """
  A live record absent from `list_running/0` fails only when the mechanism's
  `status/1` reports it absent or stopped: Docker lists only its owner's
  containers, and one created before the owner label runs unlisted.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Reconcile
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism

  defmodule Unlisting do
    @moduledoc false
    defdelegate status(sandbox), to: Lagrange.Hosting.Test.Mechanism
    def list_running, do: {:ok, []}
  end

  setup do
    {:ok, stack: Mechanism.install(:healthy, stack: :reconciling)}
  end

  @tag subject: "Lagrange.Hosting.Reconcile.reconcile_sandboxes/1"
  test "an unlisted record fails only on an absent or stopped status", %{stack: stack} do
    records =
      Map.new([:running, :absent, :stopped, :unknown, {:error, :mechanism_error}], fn answer ->
        record = running(stack)
        Mechanism.set_status(record, answer)
        {answer, record.id}
      end)

    assert {:ok, %{reconciled: 2, orphans: 0}} =
             Reconcile.reconcile_sandboxes(mechanisms: [{stack, Unlisting}])

    assert state(records[:running]) == :running
    assert state(records[:absent]) == :failed
    assert state(records[:stopped]) == :failed
    assert state(records[:unknown]) == :running
    assert state(records[{:error, :mechanism_error}]) == :running
  end

  defp running(stack) do
    id = Ash.UUID.generate()

    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: id,
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        environment_ref: Ash.UUID.generate(),
        template_ref: "reconcile-template",
        mechanism: stack
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.update!(%{mechanism_ref: "unlisted-" <> id, address: "127.0.0.1:1"},
      action: :mark_running,
      authorize?: false
    )
  end

  defp state(id), do: Ash.get!(SandboxRecord, id, authorize?: false).state
end
