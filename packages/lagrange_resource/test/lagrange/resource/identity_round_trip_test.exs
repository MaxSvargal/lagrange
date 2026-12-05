defmodule Lagrange.Resource.IdentityRoundTripTest do
  @moduledoc """
  `verification/FR-1243`: the resource kit writes two records equal on an
  identity's keys, refused in one tenant and accepted in two, and reads
  each attribute's drawn value back equal.
  """
  # protects: verification/FR-1243
  use Lagrange.Resource.Test.DataCase, async: true

  alias Lagrange.Resource.TestKit.Kit

  @moduletag timeout: 300_000

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Coded do
    @moduledoc false
    defmacro __using__(table: table) do
      quote do
        use Ash.Resource,
          domain: Lagrange.Resource.IdentityRoundTripTest.Domain,
          data_layer: AshPostgres.DataLayer,
          extensions: [Lagrange.Resource.Verification]

        postgres do
          table(unquote(table))
          repo(Lagrange.Resource.TestRepo)
        end

        multitenancy do
          strategy(:attribute)
          attribute(:tenant_id)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :string, allow_nil?: false, public?: true)
          attribute(:code, :string, allow_nil?: false, public?: true)
          attribute(:amount, :decimal, allow_nil?: false, public?: true)
        end

        identities do
          identity(:unique_code, [:code])
        end

        actions do
          defaults([:read, create: [:code, :amount]])
        end
      end
    end
  end

  defmodule Voucher do
    @moduledoc false
    use Coded, table: "kit_codes"
  end

  defmodule LooseVoucher do
    @moduledoc false
    use Coded, table: "kit_codes_loose"
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      :examples_product => Lagrange.Resource.Test.ExamplesProduct
    })
  end

  defp law(key),
    do: Enum.find(Kit.laws(Lagrange.Resource.Verification), &(&1.key == key))

  defp failure(key, resource),
    do: assert_raise(ExUnit.AssertionError, fn -> law(key).run.(resource) end).message

  @tag scenario: "verification/FR-1243/S1"
  @tag subject: "verification/FR-1243/S1/an-identity-collision"
  test "a collision in one tenant is refused on the identity, and another tenant takes the code" do
    assert law(:identity).requirement == "verification/FR-1243"
    assert law(:identity).run.(Voucher) == [{:unique_code, :refused, :accepted}]
  end

  @tag scenario: "verification/FR-1243/S2"
  @tag subject: "verification/FR-1243/S2/a-removed-identity"
  test "an identity with no unique index fails, naming the identity" do
    message = failure(:identity, LooseVoucher)
    assert message =~ inspect(LooseVoucher)
    assert message =~ ":unique_code"
    assert message =~ "takes a second record"
  end

  @tag scenario: "verification/FR-1243/S3"
  @tag subject: "verification/FR-1243/S3/a-lossy-type"
  test "a column that truncates fails the round trip and prints the shrunk value" do
    assert :ok = law(:round_trip).run.(Voucher)

    message = failure(:round_trip, LooseVoucher)
    assert message =~ "#{inspect(LooseVoucher)}.amount"
    assert message =~ ~r/Shrunk draw: Decimal.new\("/
  end

  @tag subject: "verification/FR-1243/identities-and-attributes-are-covered"
  test "the inventory lists identities and attributes as covered by the two laws" do
    facts = Map.new(Mix.Tasks.LagrangeTestKit.Inventory.entry(Voucher, [Kit]).facts)
    assert {:law, %{key: :identity}} = facts[{:identity, :unique_code}]
    assert {:law, %{key: :round_trip}} = facts[{:attribute, :amount}]
  end
end
