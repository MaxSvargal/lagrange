defmodule Lagrange.TestKit.LawsTest do
  @moduledoc "`testing/FR-1264`: one call runs every derived law of a product's domains."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Resource.Test.DataCase, async: false

  @moduletag timeout: 300_000

  alias Lagrange.Resource.Test.InvariantFixtures.{Grant, Inputs, StrippedGrant}
  alias Lagrange.TestKit.Laws

  @fx "Lagrange.TestKit.LawsTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Sealed"])) do
      Code.compile_string("""
      defmodule #{@fx}.Opaque do
        use Ash.Type
        def storage_type(_constraints), do: :string
        def cast_input(value, _constraints), do: {:ok, value}
        def cast_stored(value, _constraints), do: {:ok, value}
        def dump_to_native(value, _constraints), do: {:ok, value}
      end

      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Sealed do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: Ash.DataLayer.Ets,
          extensions: [Lagrange.Resource.Invariants]

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:seals, :integer, allow_nil?: false, public?: true, default: 0)
        end

        actions do
          defaults([:read, create: [:seals]])

          update :seal do
            require_atomic?(false)
            argument(:token, #{@fx}.Opaque, allow_nil?: false)
            change(fn changeset, _ -> Ash.Changeset.force_change_attribute(changeset, :seals, 1) end)
          end
        end

        invariants do
          invariant(:sealed_once,
            holds: expr(seals <= 1),
            after: [:seal],
            enforce: :refuse,
            explain: "Sealed twice."
          )
        end
      end
      """)
    end

    :ok
  end

  defp context, do: %{file: __ENV__.file, line: __ENV__.line}

  @tag subject: "testing/FR-1264/sound-invariants-pass-and-are-named"
  test "a sound resource's invariants pass and the run names them" do
    output =
      ExUnit.CaptureIO.capture_io(fn ->
        assert :ok =
                 Laws.assert_laws([Grant],
                   context: context(),
                   invariants: [
                     tenant: {Inputs, :tenant},
                     inputs: %{pay_from: {Inputs, :pay_from}}
                   ]
                 )
      end)

    assert output =~
             "#{inspect(Grant)}: invariant :never_overdrawn, invariant :payer_never_overdrawn"
  end

  @tag scenario: "testing/FR-1264/S1"
  test "an invariant whose actions draw no input fails by name" do
    sealed = Module.concat([@fx, "Sealed"])

    error =
      assert_raise ExUnit.AssertionError, fn ->
        ExUnit.CaptureIO.capture_io(fn -> Laws.assert_laws([sealed], context: context()) end)
      end

    assert error.message =~ "#{inspect(sealed)} invariant :sealed_once: no property"
  end

  @tag subject: "testing/FR-1264/through-the-kits"
  test "the resource kit answers the one call of the kits" do
    output =
      ExUnit.CaptureIO.capture_io(fn ->
        assert :ok =
                 LagrangeTestKit.Laws.assert_laws([Grant],
                   context: context(),
                   invariants: [
                     tenant: {Inputs, :tenant},
                     inputs: %{pay_from: {Inputs, :pay_from}}
                   ]
                 )
      end)

    assert output =~ "#{inspect(Grant)}: invariant :never_overdrawn"
  end

  @tag scenario: "testing/FR-1264/S2"
  test "an invariant whose check was removed fails through the sweep with a shrunk run" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        ExUnit.CaptureIO.capture_io(fn ->
          Laws.assert_laws([StrippedGrant],
            context: context(),
            invariants: [tenant: {Inputs, :tenant}]
          )
        end)
      end

    assert error.message =~ "#{inspect(StrippedGrant)} invariant :never_overdrawn"
    assert error.message =~ "Shrunk draw"
  end
end
