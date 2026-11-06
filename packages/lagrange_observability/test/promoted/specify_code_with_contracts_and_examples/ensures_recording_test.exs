defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.EnsuresRecordingTest do
  @moduledoc """
  `verification/FR-005/S1`: while recording through the wall recorder, the
  caller's result is unchanged, one event is emitted and one violation
  recorded.
  """
  # Sync: app_env -- switches the node's verification mode and recorder
  use Lagrange.Observability.DataCase, async: false

  alias Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Ledger

  @event Lagrange.Verification.Runtime.event()

  defp subject, do: "#{inspect(Ledger)}.withdraw_broken"

  defp recording(fun) do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Verification.Runtime => [
        mode: :record,
        recorder: Lagrange.Observability.WallRecorder
      ]
    })

    fun.()
  end

  @tag scenario: "verification/FR-005/S1"
  @tag subject: "verification/FR-005/S1/while-recording-a-broken-ensures-leaves-the"
  test "while recording, a broken ensures leaves the result alone and is recorded" do
    parent = self()
    handler = "contract-verification-#{System.unique_integer([:positive])}"

    :telemetry.attach(
      handler,
      @event,
      fn _event, measurements, metadata, _ ->
        send(parent, {:violated, measurements, metadata})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    record = Ledger |> Ash.Changeset.for_create(:create, %{balance: 10}) |> Ash.create!()

    result =
      recording(fn ->
        record |> Ash.Changeset.for_update(:withdraw_broken, %{amount: 3}) |> Ash.update()
      end)

    assert {:ok, %{balance: 13}} = result

    assert_receive {:violated, %{count: 1}, metadata}
    assert metadata.subject == subject()
    assert metadata.check == :ensures
    assert metadata.function =~ "balance_dropped?"
    refute_receive {:violated, _, _}

    assert [recorded] =
             Lagrange.Verification.Violation
             |> Ash.read!(authorize?: false)
             |> Enum.filter(&(&1.subject == subject()))

    assert recorded.check == :ensures
  end
end
