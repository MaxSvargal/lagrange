defmodule Lagrange.Resource.InvariantsTest do
  @moduledoc """
  `platform/FR-127`: an `invariant` whose `holds` reads a field `on` lacks,
  or whose `after` names an action the resource lacks, does not compile.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Compile

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defp grant(holds, after_actions) do
    module = Compile.unique(__MODULE__)

    source = """
    defmodule #{inspect(module)} do
      use Ash.Resource,
        domain: #{inspect(Domain)},
        data_layer: Ash.DataLayer.Ets,
        extensions: [Lagrange.Resource.Invariants]

      attributes do
        uuid_primary_key(:id)
        attribute(:credits_left, :integer, allow_nil?: false, default: 0, public?: true)
      end

      actions do
        defaults([:read, create: [:credits_left]])

        update :draw do
          accept([:credits_left])
        end
      end

      invariants do
        invariant :never_overdrawn, #{inspect(after_actions)} do
          holds(expr(#{holds}))
          explain("A grant cannot be drawn below zero.")
        end
      end
    end
    """

    Compile.compile(source, module)
  end

  @tag subject: "platform/FR-127/known-fields-and-actions-compile"
  test "a declaration naming known fields and actions compiles" do
    assert {:ok, _module} = grant("credits_left >= 0", [:draw])
  end

  @tag scenario: "platform/FR-127/S3"
  test "an unknown field does not compile" do
    assert {:error, %Spark.Error.DslError{} = error} =
             grant("credit_left >= 0", [:draw])

    assert Exception.message(error) =~ ":never_overdrawn reads :credit_left in holds"
  end

  @tag subject: "platform/FR-127/an-unknown-action-does-not-compile"
  test "an unknown action in after does not compile" do
    assert {:error, %Spark.Error.DslError{} = error} =
             grant("credits_left >= 0", [:withdraw])

    assert Exception.message(error) =~ ":never_overdrawn names :withdraw in after"
  end
end
