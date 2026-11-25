defmodule Lagrange.TestKit.ExamplesDrawTest do
  @moduledoc """
  `verification/FR-1246`: a row with a drawn field runs as a property under
  the gate's profile, and a failure prints the row with its shrunk literal.
  """
  # protects: verification/FR-1246
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Derive, Gate, Info, Runner}

  @fx "Lagrange.TestKit.ExamplesDrawTest.Fx"

  defp stock(name, over),
    do: """
    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        extensions: [Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:balance, :decimal, allow_nil?: false, public?: true)
      end

      actions do
        defaults([:read])

        update :ship do
          require_atomic?(false)
          argument(:qty, :decimal, allow_nil?: false)

          change(fn changeset, _ ->
            send(self(), {:shipped, changeset.arguments.qty})

            if #{over},
              do: Ash.Changeset.add_error(changeset, field: :qty, message: "is over the balance"),
              else: changeset
          end)
        end
      end

      verification do
        outcomes(:ship, [:ok, {:invalid, :qty}])
      end
    end

    defmodule #{@fx}.#{name}Ship do
      use Lagrange.Examples,
        for: {#{@fx}.#{name}, :ship},
        product: #{@fx}.Product,
        register: false

      examples given: [row: {#{@fx}.#{name}, %{balance: Decimal.new("10")}}], on: :row do
        :within_stock, [input: [qty: draw(decimal(min: 1, max: 10))]] -> :ok
        :over_stock, [input: [qty: Decimal.new("11")]] -> {:invalid, :qty}
      end
    end
    """

  @over "Decimal.gt?(changeset.arguments.qty, changeset.data.balance)"
  @over_or_equal "not Decimal.lt?(changeset.arguments.qty, changeset.data.balance)"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Product"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Product do
        @behaviour Lagrange.Examples.Product
        @impl true
        def tenant(_opts), do: %{id: Ash.UUID.generate()}
        @impl true
        def actor(kind, _tenant), do: %{role: kind}
        @impl true
        def tenant_state(tenant, _state), do: tenant
        @impl true
        def actor_kinds, do: [:clerk]
        @impl true
        def tenant_states, do: [:active]
        @impl true
        def member, do: :clerk
        @impl true
        def scope(tenant, actor), do: %{tenant: tenant.id, actor: actor}
        @impl true
        def sandbox(_tags), do: :ok
      end

      #{stock("Stock", @over)}
      #{stock("Mutant", @over_or_equal)}
      """)
    end

    :ok
  end

  defp run(companion, row) do
    Runner.run(Module.concat([@fx, companion]), row, %{file: __ENV__.file, line: __ENV__.line})
  end

  defp shipped(count \\ 0) do
    receive do
      {:shipped, _qty} -> shipped(count + 1)
    after
      0 -> count
    end
  end

  @tag scenario: "verification/FR-1246/S1"
  @tag subject: "verification/FR-1246/S1/a-drawn-row-passes"
  test "a drawn row runs the profile's count of draws, a literal row once" do
    assert :ok = run("StockShip", :within_stock)
    assert shipped() == Gate.runs()

    run("StockShip", :over_stock)
    assert shipped() == 1

    key = "#{@fx}.Stock.ship/within_stock"
    assert %{key: ^key} = Info.example(Module.concat([@fx, "StockShip"]), :within_stock)
  end

  @tag scenario: "verification/FR-1246/S2"
  @tag subject: "verification/FR-1246/S2/a-failure-prints-a-literal-row"
  test "a mutant that refuses the balance itself fails and prints the literal row" do
    error = assert_raise ExUnit.AssertionError, fn -> run("MutantShip", :within_stock) end
    assert error.message =~ ~s|:within_stock, [input: [qty: Decimal.new("10")]] -> :ok|
  end

  @tag subject: "verification/FR-1246/a-derived-example-takes-one-draw"
  test "an example derived from a drawn row holds one literal draw" do
    companion = Module.concat([@fx, "StockShip"])

    assert %{values: %{missing: true, input: [qty: %Decimal{}]}} =
             Info.example(companion, :missing_row)

    assert %{derived: {:within_stock, :missing}} = meta = Info.example(companion, :missing_row)
    refute Map.has_key?(meta, :row)
    assert %{input: [qty: %Decimal{}]} = Derive.values(companion, meta)
  end
end
