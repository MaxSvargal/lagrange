defmodule Lagrange.Resource.InvariantsTest do
  @moduledoc "`platform/FR-127`: a declared invariant is checked in the transaction that could break it."
  use ExUnit.Case, async: true

  alias Lagrange.Resource.Test.Compile
  alias Lagrange.Resource.Test.Invariants.Domain

  for {label, declaration, message} <- [
        {"a field `on` does not have",
         "holds: expr(credit_left >= 0), after: [:draw], enforce: :refuse",
         ~r/invariant :broken reads :credit_left/},
        {"a field across a relationship that does not exist",
         "holds: expr(owner.credits_left >= 0), after: [:draw], enforce: :refuse",
         ~r/invariant :broken reads :owner/},
        {"an action the resource does not have",
         "holds: expr(credits_left >= 0), after: [:withdraw], enforce: :refuse",
         ~r/invariant :broken names :withdraw in `after`/},
        {"an action that writes nothing",
         "holds: expr(credits_left >= 0), after: [:read], enforce: :refuse",
         ~r/invariant :broken names :read in `after`/},
        {"another resource's rows without keys",
         "on: Lagrange.Resource.Test.Invariants.Other, holds: expr(true), after: [:draw], enforce: :refuse",
         ~r/invariant :broken is on .* names no `keys`/}
      ] do
    @tag scenario: "platform/FR-127/S3"
    test "#{label} does not compile" do
      module = Compile.unique(__MODULE__)

      source = """
      defmodule #{inspect(module)} do
        use Ash.Resource,
          domain: #{inspect(Domain)},
          data_layer: Ash.DataLayer.Ets,
          extensions: [Lagrange.Resource.Invariants]

        attributes do
          uuid_primary_key(:id)
          attribute(:credits_left, :integer, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read, create: :*])

          update :draw do
            accept([:credits_left])
          end
        end

        invariants do
          invariant(:broken, #{unquote(declaration)}, explain: "No credits left.")
        end
      end
      """

      assert {:error, %Spark.Error.DslError{} = error} = Compile.compile(source, module)
      assert Exception.message(error) =~ unquote(Macro.escape(message))
    end
  end
end
