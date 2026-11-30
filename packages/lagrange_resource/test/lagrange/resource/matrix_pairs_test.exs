defmodule Lagrange.Resource.MatrixPairsTest do
  @moduledoc """
  `verification/FR-1242`: precommit's real matrix calls cover every pair of
  values of any two of actor kind, tenant state, row state and input class;
  a call that disagrees with the catalogue prints its cell.
  """
  # protects: verification/FR-1242
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Matrix, Pairs}

  @fx "Lagrange.Resource.MatrixPairsTest.Fx"

  @dimensions [
    [:owner, :clerk, :viewer],
    [:open, :closed],
    [:draft, :posted, :void],
    [:base, :required]
  ]

  defp note(name, create) do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true)
        attribute(:memo, :string, public?: true)
        attribute(:status, :atom, default: :draft, public?: true, constraints: [one_of: [:draft, :posted, :void]])
      end

      actions do
        defaults([:read])

        create :create do
          accept([:tenant_id, :title, :memo])
        end

        update :retitle do
          require_atomic?(false)
          accept([:title, :memo])
        end
      end

      policies do
        policy action(:create) do
          #{create}
        end

        policy action(:retitle) do
          authorize_if(#{@fx}.ActiveCompany)
        end

        policy action_type(:read) do
          authorize_if(always())
        end
      end

      verification do
        state(:draft, status: :draft)
        state(:posted, status: :posted)
        state(:void, status: :void)
      end
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Note"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Product do
        @behaviour Lagrange.Examples.Product
        alias Lagrange.Resource.Test.ExamplesProduct, as: P
        defdelegate tenant(opts), to: P
        defdelegate actor(kind, tenant), to: P
        defdelegate scope(tenant, actor), to: P
        def tenant_state(tenant, :open), do: P.tenant_state(tenant, :active)
        def tenant_state(tenant, :closed), do: P.tenant_state(tenant, :suspended)
        def actor_kinds, do: [:owner, :clerk, :viewer]
        def tenant_states, do: [:open, :closed]
        def member, do: :clerk
      end

      defmodule #{@fx}.ActiveCompany do
        use Ash.Policy.SimpleCheck
        def describe(_opts), do: "a writer of an open company"
        def match?(%{role: role, company_state: :active}, _context, _opts), do: role in [:owner, :clerk]
        def match?(_actor, _context, _opts), do: false
      end

      defmodule #{@fx}.ClosedClerk do
        use Ash.Policy.SimpleCheck
        def describe(_opts), do: "a clerk of a closed company"
        def match?(actor, _context, _opts), do: actor.role == :clerk and actor.company_state == :suspended
      end

      #{note("Note", "authorize_if(#{@fx}.ActiveCompany)")}
      #{note("Mutant", "authorize_if(#{@fx}.ActiveCompany)\n authorize_if(#{@fx}.ClosedClerk)")}
      """)
    end

    :ok
  end

  setup do
    test = self()
    handler = "matrix-pairs-#{System.unique_integer()}"

    :telemetry.attach(
      handler,
      [:lagrange, :examples, :matrix, :call],
      fn _event, _measure, meta, _config -> send(test, {:call, meta}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  defp check(name, gate) do
    resource = Module.concat([@fx, name])

    Matrix.check(resource,
      product: Module.concat([@fx, "Product"]),
      gate: gate,
      touched: :all,
      expected: fn
        _resource, :read, _kind, _state -> :allow
        _resource, _action, kind, :open when kind in [:owner, :clerk] -> :allow
        _resource, _action, _kind, _state -> :refuse
      end
    )
  end

  defp calls(action, acc \\ []) do
    receive do
      {:call, %{cell: {_resource, ^action, kind, state}} = meta} ->
        calls(action, [[kind, state, meta.row_state, meta.input_class] | acc])

      {:call, _other} ->
        calls(action, acc)
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp covered(rows), do: rows |> Enum.flat_map(&Pairs.pairs/1) |> MapSet.new()

  @tag scenario: "verification/FR-1242/S1"
  @tag subject: "verification/FR-1242/S1/pairs-are-covered"
  test "36 cells are covered by fewer calls, every pair of values in one" do
    rows = Pairs.rows(@dimensions)

    assert length(rows) < 36
    assert covered(rows) == covered(Pairs.product(@dimensions))
  end

  @tag scenario: "verification/FR-1242/S1"
  @tag subject: "verification/FR-1242/S1/precommit-makes-the-arrays-calls"
  test "precommit calls the covering array of an action's dimensions, prepush every cell" do
    assert {:ok, _decisions} = check("Note", :precommit)
    made = calls(:retitle)

    dimensions = [
      [:owner, :clerk, :viewer],
      [:open, :closed],
      [:base, :draft, :posted, :void],
      [:base, :required]
    ]

    assert covered(made) == covered(Pairs.product(dimensions))
    assert length(made) < 48

    assert {:ok, _decisions} = check("Note", :prepush)
    assert length(calls(:retitle)) == 48
  end

  @tag scenario: "verification/FR-1242/S2"
  @tag subject: "verification/FR-1242/S2/a-pairwise-fault"
  test "a mutant that admits a clerk only on a closed tenant fails a real call, printing its cell" do
    assert {:error, failures} = check("Mutant", :precommit)

    assert Enum.any?(failures, fn failure ->
             failure =~ "cell clerk, closed" and
               failure =~ "the catalogue refuses, the call succeeded"
           end)
  end

  @tag scenario: "verification/FR-1242/S3"
  @tag subject: "verification/FR-1242/S3/the-same-array-twice"
  test "one matrix gives one list of calls" do
    assert Pairs.rows(@dimensions) == Pairs.rows(@dimensions)

    assert {:ok, _decisions} = check("Note", :precommit)
    first = calls(:create)
    assert {:ok, _decisions} = check("Note", :precommit)
    assert first != [] and calls(:create) == first
  end
end
