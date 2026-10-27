defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Checks do
  @moduledoc false
  def balance_dropped?(record, changeset) do
    record.balance == changeset.data.balance - Ash.Changeset.get_argument(changeset, :amount)
  end
end

defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Move do
  @moduledoc false
  use Ash.Resource.Change

  def change(changeset, opts, _context) do
    amount = Ash.Changeset.get_argument(changeset, :amount)

    Ash.Changeset.force_change_attribute(
      changeset,
      :balance,
      changeset.data.balance + opts[:sign] * amount
    )
  end
end

defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx.Ledger do
  @moduledoc false
  alias Lagrange.Observability.Promoted.SpecifyCodeWithContractsAndExamples.Fx

  use Ash.Resource,
    domain: Fx.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [Lagrange.Resource.Verification]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:balance, :integer, allow_nil?: false, default: 0, public?: true)
  end

  actions do
    defaults([:read, create: [:balance]])

    update :withdraw_broken do
      require_atomic?(false)
      argument(:amount, :integer, allow_nil?: false, constraints: [min: 1])
      change({Fx.Move, sign: 1})
    end
  end

  verification do
    outcomes(:withdraw_broken, [:ok])
    ensures(:withdraw_broken, {Fx.Checks, :balance_dropped?})
  end
end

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
