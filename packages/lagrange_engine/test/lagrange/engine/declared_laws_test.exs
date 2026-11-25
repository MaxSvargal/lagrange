defmodule Lagrange.Engine.DeclaredLawsTest do
  @moduledoc """
  `verification/FR-1244`: `commutes`, `conserves` and `compensates` derive a
  property each, which passes on a declaration that keeps the relation and
  fails on one that does not, printing the shrunk sequence.
  """
  # protects: verification/FR-1244
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Engine.Flow.Dsl.Verifiers.CompensatesResolve
  alias Lagrange.Engine.Test.{FlowKit, FlowLaws}
  alias Lagrange.Examples.RelationLaws
  alias Lagrange.Resource.Verification
  alias LagrangeTestKit.Mutants

  @moduletag timeout: 300_000

  @fx "Lagrange.Engine.DeclaredLawsTest.Fx"

  @resource """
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
  end
  """

  # The document keeps what it posted, or the running total it read unlocked.
  @stamps "changeset.data.amount"
  @reads_total "total.amount"

  defp document(name, stamp),
    do: """
    defmodule #{@fx}.#{name} do
      #{@resource}

      attributes do
        attribute(:amount, :integer, allow_nil?: false, public?: true, constraints: [min: 1, max: 100])
        attribute(:stamp, :integer, public?: true, writable?: false)
      end

      actions do
        defaults([:read])

        update :post do
          require_atomic?(false)
          accept([])

          change(fn changeset, _context ->
            Ash.Changeset.before_action(changeset, fn changeset ->
              total = #{@fx}.Totals.of(changeset.data.tenant_id)
              Ash.Seed.update!(total, %{amount: total.amount + changeset.data.amount})
              Ash.Changeset.force_change_attribute(changeset, :stamp, #{stamp})
            end)
          end)
        end
      end

      verification do
        commutes([:post])
      end
    end
    """

  @exact "qty"
  @rounds "Decimal.round(qty, 0)"

  defp stock(name, received, guard \\ "true"),
    do: """
    defmodule #{@fx}.#{name} do
      #{@resource}

      attributes do
        attribute(:quantity, :decimal, allow_nil?: false, public?: true, constraints: [min: 0, max: 1000])
      end

      actions do
        defaults([:read])

        update :transfer do
          require_atomic?(false)
          accept([])
          argument(:to, :uuid, allow_nil?: false)
          argument(:qty, :decimal, allow_nil?: false, constraints: [min: 0, max: 1000])

          change(fn changeset, _context ->
            qty = changeset.arguments.qty

            other = Ash.get!(#{@fx}.#{name}, changeset.arguments.to, authorize?: false)
            left = Decimal.sub(changeset.data.quantity, qty)
            got = Decimal.add(other.quantity, #{received})

            if #{guard} and not Decimal.negative?(left) and Decimal.compare(got, 1000) != :gt do
              Ash.Changeset.before_action(changeset, fn changeset ->
                Ash.Seed.update!(other, %{quantity: got})
                Ash.Changeset.force_change_attribute(changeset, :quantity, left)
              end)
            else
              Ash.Changeset.add_error(changeset, field: :qty, message: "is refused")
            end
          end)
        end
      end

      verification do
        conserves(:quantity, over: [:transfer])
      end
    end
    """

  # The step writes a reservation, and its compensation deletes it or only marks it.
  defp flow(name, undo),
    do: """
    defmodule #{@fx}.#{name}Reserve do
      @behaviour Lagrange.Engine.Flow.Step

      @impl true
      def run(%{"input" => %{qty: qty}}, context) do
        tenant = Ash.Scope.to_opts(context.scope)[:tenant]
        row = Ash.Seed.seed!(#{@fx}.Reservation, %{tenant_id: tenant, qty: qty})
        {:ok, %{"id" => row.id}}
      end

      def run(_state, _context), do: {:error, :no_quantity}

      @impl true
      def compensate(%{"id" => id}, _context) do
        row = Ash.get!(#{@fx}.Reservation, id, authorize?: false)
        #{undo}
        :ok
      end
    end

    defmodule #{@fx}.#{name} do
      use Lagrange.Engine.Flow

      flow do
        step :reserve do
          run(#{@fx}.#{name}Reserve)
          compensate(#{@fx}.#{name}Reserve)
        end
      end

      verification do
        compensates(:reserve, input: {#{@fx}.Generators, :reserve}, over: [#{@fx}.Reservation])
      end
    end
    """

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Domain"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          resource(#{@fx}.Total)
          resource(#{@fx}.Reservation)
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Total do
        #{@resource}

        attributes do
          attribute(:amount, :integer, allow_nil?: false, public?: true, default: 0)
        end

        actions do
          defaults([:read])
        end
      end

      defmodule #{@fx}.Reservation do
        #{@resource}

        attributes do
          attribute(:qty, :integer, allow_nil?: false, public?: true)
          attribute(:released, :boolean, allow_nil?: false, public?: true, default: false)
        end

        actions do
          defaults([:read, :destroy])
        end
      end

      defmodule #{@fx}.Totals do
        def of(tenant) do
          #{@fx}.Total
          |> Ash.read!(authorize?: false)
          |> Enum.find(&(&1.tenant_id == tenant))
          |> Kernel.||(Ash.Seed.seed!(#{@fx}.Total, %{tenant_id: tenant, amount: 0}))
        end
      end

      defmodule #{@fx}.Generators do
        def reserve, do: StreamData.fixed_map(%{qty: StreamData.positive_integer()})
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

      #{document("Document", @stamps)}
      #{document("Running", @reads_total)}
      #{stock("Stock", @exact)}
      #{stock("Rounding", @rounds)}
      #{stock("Frozen", @exact, "false")}
      #{flow("Reserving", "Ash.destroy!(row, authorize?: false)")}
      #{flow("Leaving", "Ash.Seed.update!(row, %{released: true})")}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp check(name) do
    [law] = Verification.Info.relations(fx(name))
    context = %{file: __ENV__.file, line: __ENV__.line}
    RelationLaws.check(fx(name), law, context, product: fx("Product"))
  end

  describe "verification/FR-1244/S1" do
    @describetag scenario: "verification/FR-1244/S1"

    @tag subject: "verification/FR-1244/S1/an-order-dependent-post"
    test "a post that stores the running total it read fails, printing two documents and both orders" do
      error = assert_raise ExUnit.AssertionError, fn -> check("Running") end
      assert error.message =~ "commutes [:post]"
      assert error.message =~ "Document 1: :post"
      assert error.message =~ "Document 2: :post"
      assert error.message =~ "document 1 (:post) then document 2 (:post)"
      assert error.message =~ "document 2 (:post) then document 1 (:post)"
    end

    @tag subject: "verification/FR-1244/S1/posts-that-commute"
    test "posts that only add to the total commute" do
      assert :ok = check("Document")
    end
  end

  describe "verification/FR-1244/S2" do
    @describetag scenario: "verification/FR-1244/S2"

    @tag subject: "verification/FR-1244/S2/a-leaking-transfer"
    test "a transfer that rounds one side fails naming the measure and the shrunk transfer" do
      error = assert_raise ExUnit.AssertionError, fn -> check("Rounding") end
      assert error.message =~ "conserves :quantity"
      assert error.message =~ ~r/Sequence:\n:transfer on row \d with %\{.*qty:/
    end

    @tag subject: "verification/FR-1244/S2/a-transfer-that-conserves"
    test "an exact transfer keeps the sum" do
      assert :ok = check("Stock")
    end

    @tag subject: "verification/FR-1244/a-law-no-draw-runs"
    test "a law whose action refuses every draw fails, and does not pass vacuously" do
      error = assert_raise ExUnit.AssertionError, fn -> check("Frozen") end
      assert error.message =~ "no draw ran"
    end
  end

  describe "verification/FR-1244/S3" do
    @describetag scenario: "verification/FR-1244/S3"

    @tag subject: "verification/FR-1244/S3/a-compensation-that-leaves-a-trace"
    test "a compensation that leaves its reservation fails naming the step and the row" do
      error =
        assert_raise ExUnit.AssertionError, fn ->
          FlowLaws.assert_laws(fx("Leaving"), product: fx("Product"))
        end

      assert error.message =~ ":reserve and its compensation"
      assert error.message =~ "Reservation :new"
      assert error.message =~ "released: true"
    end

    @tag subject: "verification/FR-1244/S3/a-compensation-that-undoes"
    test "a compensation that deletes its reservation passes" do
      assert :ok = FlowLaws.assert_laws(fx("Reserving"), product: fx("Product"))
    end
  end

  @tag subject: "verification/FR-1240/the-flow-kits-law-kills-its-mutant"
  test "the flow kit has every part and its law kills its mutant" do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{examples_product: fx("Product")})
    assert FlowKit in LagrangeTestKit.Kit.all()
    assert LagrangeTestKit.Kit.check(apps: [], kits: [FlowKit]) == []
    assert Mutants.prove(FlowKit, %{compensates: {fx("Reserving"), fx("Leaving")}}) == []
    assert FlowKit.facts(fx("Reserving")) == [compensates: :reserve]
  end

  @tag subject: "verification/FR-1244/an-unknown-name-does-not-compile"
  test "a law naming no action, field or compensated step is refused" do
    declarations = Verification.Verifiers.Declarations
    document = document("Document", @stamps)
    stock = stock("Stock", @exact)
    flow = flow("Reserving", "row")
    step = "    compensate(#{@fx}.ReservingReserve)\n"

    refused(
      declarations,
      "Document",
      document,
      "commutes([:post])",
      "commutes([:void])",
      ":void, which"
    )

    refused(
      declarations,
      "Stock",
      stock,
      "conserves(:quantity",
      "conserves(:weight",
      ":weight, which"
    )

    refused(declarations, "Stock", stock, "over: [:transfer]", "over: [:move]", ":move, which")

    refused(
      CompensatesResolve,
      "Reserving",
      flow,
      "compensates(:reserve",
      "compensates(:ship",
      ":ship is no step"
    )

    refused(CompensatesResolve, "Reserving", flow, step, "", "declares no compensation")
  end

  defp refused(verifier, name, source, from, to, message) do
    assert source =~ from
    bad = "#{@fx}.Bad#{System.unique_integer([:positive])}"
    source = source |> String.replace(from, to) |> String.replace("#{@fx}.#{name}", bad)

    # Spark prints a verifier's error as a warning; the gate compiles with warnings as errors.
    ExUnit.CaptureIO.capture_io(:stderr, fn -> Code.compile_string(source) end)
    {:error, error} = verifier.verify(Module.concat([bad]).spark_dsl_config())
    assert Exception.message(error) =~ message
  end
end
