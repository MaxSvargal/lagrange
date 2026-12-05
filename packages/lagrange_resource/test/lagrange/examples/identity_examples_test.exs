defmodule Lagrange.Examples.IdentityExamplesTest do
  @moduledoc "`verification/FR-9111`: an identity example follows how the action treats the identity."
  # protects: verification/FR-9111
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.IdentityExamplesTest.Fx"
  @uuid ~r/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/

  defp code(name, change) do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:key, :string, allow_nil?: false, public?: true)
        attribute(:label, :string, public?: true)
        attribute(:note, :string, public?: true)
      end

      identities do
        identity(:unique_key, [:key], pre_check_with: #{@fx}.Domain)
      end

      actions do
        defaults([:read])

        create :seed do
          accept([:key, :label, :note])
          upsert?(true)
          upsert_identity(:unique_key)
          upsert_fields([:label])
          #{change}
        end
      end
    end
    """
  end

  defp suite(name, resource) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{resource}],
        product: Lagrange.Resource.Test.ExamplesProduct,
        derive: [:identities],
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "CodeSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Suffix do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          key = Ash.Changeset.get_attribute(changeset, :key)
          suffix = System.unique_integer([:positive])
          Ash.Changeset.force_change_attribute(changeset, :key, "\#{key}-\#{suffix}")
        end
      end

      #{code("Code", "")}
      #{code("SuffixCode", "change(#{@fx}.Suffix)")}

      defmodule #{@fx}.Charge do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:provider, :string, allow_nil?: false, public?: true)
          attribute(:ref, :string, public?: true)
        end

        identities do
          identity(:unique_payment, [:provider, :ref], pre_check_with: #{@fx}.Domain)
        end

        actions do
          defaults([:read])

          create :open do
            accept([:provider])
          end
        end
      end

      defmodule #{@fx}.Account do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:provider, :string, allow_nil?: false, public?: true)
          attribute(:customer_ref, :string, public?: true)
        end

        identities do
          identity(:one_per_provider, [:tenant_id, :provider], pre_check_with: #{@fx}.Domain)
          identity(:unique_customer, [:provider, :customer_ref], pre_check_with: #{@fx}.Domain)
        end

        actions do
          defaults([:read])

          create :ensure do
            accept([:tenant_id, :provider, :customer_ref])
            upsert?(true)
            upsert_identity(:one_per_provider)
          end
        end
      end

      #{suite("CodeSuite", "Code")}
      #{suite("SuffixSuite", "SuffixCode")}
      #{suite("ChargeSuite", "Charge")}
      #{suite("AccountSuite", "Account")}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp companion(suite, resource, action),
    do:
      Module.concat([
        fx(suite),
        "#{@fx}.#{resource}" |> String.replace(".", ""),
        Macro.camelize("#{action}")
      ])

  defp names(companion), do: Enum.map(Info.examples(companion), & &1.name)

  # Each example runs in a process of its own, as each test does: the ETS
  # table is private to its process.
  defp run(companion, name),
    do: fn -> Domain.run(companion, name, %{}) end |> Task.async() |> Task.await(60_000)

  defp run_all(companion) do
    for name <- names(companion), do: assert(run(companion, name) == :ok, inspect(name))
  end

  @tag scenario: "verification/FR-9111/S1"
  test "an upsert keeps one row" do
    companion = companion("CodeSuite", "Code", :seed)

    assert :"unique_key/upsert" in names(companion)
    refute :"unique_key/duplicate" in names(companion)

    refute Info.key({fx("Code"), :seed}, :"unique_key/duplicate") in fx("CodeSuite").__lagrange_keys__()

    run_all(companion)
  end

  @tag scenario: "verification/FR-9111/S2"
  test "an upsert that writes a second row fails" do
    companion = companion("SuffixSuite", "SuffixCode", :seed)

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Domain.run(companion, :"unique_key/upsert", %{})
      end

    assert error.message =~ "unique_key"
    assert [first, second] = @uuid |> Regex.scan(error.message) |> List.flatten() |> Enum.uniq()
    assert first != second
  end

  @tag scenario: "verification/FR-9111/S3"
  test "a key the action does not take is reported" do
    companion = companion("ChargeSuite", "Charge", :open)
    key = Info.key({fx("Charge"), :open}, :unique_payment)

    refute Enum.any?(names(companion), &(Atom.to_string(&1) =~ "unique_payment"))
    assert {^key, reason} = List.keyfind(fx("ChargeSuite").__lagrange_skipped__(), key, 0)
    assert reason =~ ":unique_payment"
    assert reason =~ ":open"
    assert reason =~ ":ref"
    run_all(companion)
  end

  @tag scenario: "verification/FR-9111/S4"
  test "an identity the upsert answers is reported" do
    companion = companion("AccountSuite", "Account", :ensure)
    key = Info.key({fx("Account"), :ensure}, :unique_customer)

    assert :"one_per_provider/upsert" in names(companion)
    refute :"unique_customer/duplicate" in names(companion)
    assert {^key, reason} = List.keyfind(fx("AccountSuite").__lagrange_skipped__(), key, 0)
    assert reason =~ ":unique_customer"
    assert reason =~ ":one_per_provider"
    run_all(companion)
  end
end
