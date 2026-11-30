defmodule Lagrange.Resource.ActionLawsTest do
  @moduledoc "`testing/FR-1265`: idempotence and inverse actions are declared laws."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.ActionLaws
  alias Lagrange.Resource.Invariants.Info

  @fx "Lagrange.Resource.ActionLawsTest.Fx"

  defp ledger(name, post: post, reverse: reverse, laws: laws) do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        extensions: [Lagrange.Resource.Invariants]

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:balance, :integer, allow_nil?: false, public?: true, constraints: [min: 0, max: 1000])
        attribute(:posted, :boolean, allow_nil?: false, public?: true, default: false)
      end

      actions do
        defaults([:read, create: [:tenant_id, :balance]])

        update :post do
          require_atomic?(false)
          argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 100])
          change(fn changeset, _ -> #{post} end)
        end

        update :reverse do
          require_atomic?(false)
          argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 100])
          change(fn changeset, _ -> #{reverse} end)
        end
      end

      invariants do
        #{laws}
      end
    end
    """
  end

  @add "Ash.Changeset.force_change_attribute(changeset, :balance, changeset.data.balance + changeset.arguments.amount)"
  @add_fee "Ash.Changeset.force_change_attribute(changeset, :balance, changeset.data.balance + changeset.arguments.amount + 1)"
  @mark "Ash.Changeset.force_change_attribute(changeset, :posted, true)"
  @sub "Ash.Changeset.force_change_attribute(changeset, :balance, changeset.data.balance - changeset.arguments.amount)"
  @sub_fee "Ash.Changeset.force_change_attribute(changeset, :balance, changeset.data.balance - changeset.arguments.amount - 1)"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Domain"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      #{ledger("Marking", post: @mark, reverse: @sub, laws: "idempotent(:post)")}
      #{ledger("Doubling", post: @add, reverse: @sub, laws: "idempotent(:post)")}
      #{ledger("Exact", post: @add_fee, reverse: @sub_fee, laws: "inverse(:reverse, of: :post, measure: expr(balance))")}
      #{ledger("Leaky", post: @add_fee, reverse: @sub, laws: "inverse(:reverse, of: :post, measure: expr(balance))")}
      """)
    end

    :ok
  end

  defp check(name) do
    resource = Module.concat([@fx, name])
    [law] = Info.laws(resource)

    ActionLaws.check(resource, law, %{file: __ENV__.file, line: __ENV__.line},
      product: Lagrange.Resource.Test.ExamplesProduct
    )
  end

  @tag subject: "testing/FR-1265/a-kept-law-passes"
  test "a law the actions keep passes" do
    assert :ok = check("Marking")
    assert :ok = check("Exact")
    assert [] = Info.invariants(Module.concat([@fx, "Exact"]))
  end

  @tag scenario: "testing/FR-1265/S1"
  test "a repeated post that doubles a balance fails, printing both" do
    error = assert_raise ExUnit.AssertionError, fn -> check("Doubling") end
    assert error.message =~ ":post twice differs from once"
    assert error.message =~ "after one"
    assert error.message =~ "after two"
  end

  @tag scenario: "testing/FR-1265/S2"
  test "a reverse that leaves the fee fails, printing the balance before and after" do
    error = assert_raise ExUnit.AssertionError, fn -> check("Leaky") end
    assert error.message =~ ":reverse does not undo :post"
    assert error.message =~ "before :post"
  end

  @tag scenario: "testing/FR-1265/S3"
  test "a law naming a missing action does not compile" do
    error =
      assert_raise Spark.Error.DslError, fn ->
        Code.compile_string(
          ledger("Missing", post: @mark, reverse: @sub, laws: "idempotent(:repost)")
          |> String.replace("defmodule #{@fx}.Missing", "defmodule #{@fx}.Missing")
        )
      end

    assert Exception.message(error) =~ ":repost"
  end
end
