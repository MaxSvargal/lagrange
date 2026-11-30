defmodule Lagrange.Verification.ProductionModeTest do
  @moduledoc """
  `verification/FR-005`: in production a violated contract records and
  changes nothing by default; a product may choose `:refuse` per contract,
  which rolls the action back with an error blaming the action; dev and
  test assert whatever production says.
  """
  # protects: verification/FR-005
  use ExUnit.Case, async: true

  alias Lagrange.Resource.TestRepo
  alias Lagrange.Verification.Runtime

  defmodule Checks do
    @moduledoc false
    def never(_result, _source), do: false
  end

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Ledger do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource.Verification]

    postgres do
      table("verification_probes")
      repo(Lagrange.Resource.TestRepo)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:subject, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read])

      create :withdraw do
        accept([:subject])
      end
    end

    verification do
      ensures(:withdraw, {Checks, :never})
    end
  end

  @subject "#{inspect(Ledger)}.withdraw"

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(TestRepo)
    :ok
  end

  defp configure(runtime, production) do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Verification.Runtime =>
        [recorder: Lagrange.Resource.Test.Fakes.Recorder] ++ runtime ++ production
    })
  end

  defp withdraw,
    do: Ledger |> Ash.Changeset.for_create(:withdraw, %{subject: "w"}) |> Ash.create()

  defp recorded do
    TestRepo.query!("SELECT \"check\" FROM recorded_violations WHERE subject = $1", [@subject]).rows
  end

  @tag scenario: "verification/FR-005/S1"
  @tag subject: "verification/FR-005/S1/production-records-and-keeps-the-result"
  test "production by default records the violation and keeps the result" do
    configure([mode: :production], [])

    assert {:ok, %Ledger{subject: "w"}} = withdraw()
    assert [["ensures"]] = recorded()
  end

  @tag scenario: "verification/FR-005/S2"
  @tag subject: "verification/FR-005/S2/a-step-check-records-and-the-run-goes-on"
  test "a step's check in production records against its run and the work goes on" do
    configure([mode: :production], production: :refuse)

    assert :ok =
             Runtime.check("Flow.step", :invariant, "Checks.never/2", false, %{run_id: "run-1"})
  end

  @tag scenario: "verification/FR-005/S3"
  @tag subject: "verification/FR-005/S3/a-product-chooses-refusal"
  test "refusal for withdraw's ensures rolls back, blames the action and still records" do
    configure([mode: :production], production: :record, overrides: %{@subject => :refuse})

    assert {:error, error} = withdraw()
    assert Exception.message(error) =~ "ensures #{inspect(Checks)}.never/2 does not hold"
    assert Exception.message(error) =~ "blaming the action"
    assert Ash.read!(Ledger) == []
    assert [["ensures"]] = recorded()
  end

  @tag scenario: "verification/FR-005/S4"
  @tag subject: "verification/FR-005/S4/dev-asserts-whatever-production-says"
  test "with no mode set, a test asserts though production records" do
    configure([], production: :record)

    message =
      try do
        withdraw()
        "no violation"
      rescue
        error -> Exception.message(error)
      end

    assert message =~ "#{@subject}: ensures #{inspect(Checks)}.never/2 does not hold"
  end
end
