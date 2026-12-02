defmodule Lagrange.Examples.GateProfileTest.Fx do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Examples.GateProfileTest.Fx.Person)
    resource(Lagrange.Examples.GateProfileTest.Fx.Note)
    resource(Lagrange.Examples.GateProfileTest.Fx.Other)
  end
end

defmodule Lagrange.Examples.GateProfileTest.Fx.Person do
  @moduledoc "An actor of any of six kinds."
  use Ash.Resource,
    domain: Lagrange.Examples.GateProfileTest.Fx,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:company_id, :uuid, public?: true, allow_nil?: false)
    attribute(:role, :atom, public?: true)
  end

  actions do
    defaults([:read, create: [:company_id, :role]])
  end
end

for name <- [Note, Other] do
  defmodule Module.concat(Lagrange.Examples.GateProfileTest.Fx, name) do
    @moduledoc "A note four of six kinds may create."
    use Ash.Resource,
      domain: Lagrange.Examples.GateProfileTest.Fx,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
      attribute(:title, :string, public?: true, allow_nil?: false)
    end

    actions do
      defaults([:read, create: [:tenant_id, :title]])
    end

    policies do
      policy action_type(:create) do
        authorize_if(actor_attribute_equals(:role, :clerk))
        authorize_if(actor_attribute_equals(:role, :owner))
        authorize_if(actor_attribute_equals(:role, :manager))
        authorize_if(actor_attribute_equals(:role, :auditor))
      end

      policy action_type(:read) do
        authorize_if(always())
      end
    end
  end
end

defmodule Lagrange.Examples.GateProfileTest.Fx.SixKinds do
  @moduledoc "The shop's tenants with six actor kinds, four allowed to create a note."
  @behaviour Lagrange.Examples.Product

  alias Lagrange.Resource.Test.Shop

  @impl true
  defdelegate tenant(opts), to: Shop.Product

  @impl true
  defdelegate tenant_state(tenant, state), to: Shop.Product

  @impl true
  def actor(kind, company),
    do:
      Ash.Seed.seed!(Lagrange.Examples.GateProfileTest.Fx.Person, %{
        company_id: company.id,
        role: kind
      })

  @impl true
  def actor_kinds, do: [:clerk, :owner, :manager, :auditor, :viewer, :guest]

  @impl true
  def tenant_states, do: [:active]

  @impl true
  def member, do: :clerk
end

defmodule Lagrange.Examples.GateProfileTest do
  @moduledoc "`verification/FR-1239`: a derived suite's cost is bounded per gate."
  # Sync: global_state -- counts matrix calls through a telemetry handler and the gate's call table
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Gate, Matrix}
  alias Lagrange.Examples.GateProfileTest.Fx
  alias Lagrange.Examples.GateProfileTest.Fx.{Note, Other, SixKinds}

  @allowed [:clerk, :owner, :manager, :auditor]

  setup do
    test = self()
    handler = "gate-profile-#{System.unique_integer()}"

    :telemetry.attach_many(
      handler,
      [[:lagrange, :examples, :matrix, :can], [:lagrange, :examples, :matrix, :call]],
      fn [_, _, _, kind], _measure, meta, _config -> send(test, {kind, meta.cell}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  defp decide_all(resource, gate) do
    for {resource, action, kind, state} = cell <- Matrix.cells({resource, :create}, SixKinds) do
      decision = Matrix.decide(cell, SixKinds, gate: gate)
      wanted = if kind in @allowed, do: :allow, else: :refuse
      assert {resource, action, kind, state, decision} == {resource, action, kind, state, wanted}
      decision
    end
  end

  defp drain(kind, acc \\ []) do
    receive do
      {^kind, cell} -> drain(kind, [cell | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag subject: "verification/FR-1239/S1"
  test "precommit checks every cell and calls once per action and decision" do
    decide_all(Note, :precommit)

    assert length(drain(:can)) == 6

    assert [{Note, :create, :clerk, :active}, {Note, :create, :viewer, :active}] ==
             drain(:call)
  end

  @tag subject: "verification/FR-1239/S2"
  test "prepush calls every cell" do
    decide_all(Note, :prepush)

    assert length(drain(:can)) == 6
    assert length(drain(:call)) == 6
  end

  @tag subject: "verification/FR-1239/S3"
  test "under precommit only a touched resource's examples run, the others named" do
    {suites, _unbuildable, skipped} =
      Domain.plan(Fx, __MODULE__,
        resources: [Note, Other],
        product: SixKinds,
        gate: :precommit,
        touched: [Note]
      )

    assert Enum.map(suites, fn {_companion, subject, _examples} -> subject end)
           |> Enum.uniq()
           |> Enum.all?(&match?({Note, _action}, &1))

    assert {"#{inspect(Other)}.create", "untouched under precommit"} in skipped
    refute Enum.any?(skipped, fn {key, _reason} -> String.starts_with?(key, inspect(Note)) end)

    {suites, _unbuildable, skipped} =
      Domain.plan(Fx, __MODULE__,
        resources: [Note, Other],
        product: SixKinds,
        gate: :prepush,
        touched: [Note]
      )

    assert Enum.any?(suites, &match?({_companion, {Other, :create}, _examples}, &1))
    refute Enum.any?(skipped, fn {_key, reason} -> reason == "untouched under precommit" end)
    assert Gate.selected?(Other, gate: :prepush, touched: [Note])
  end

  @tag subject: "verification/FR-1239/a-falling-profile-is-refused"
  test "a property profile whose counts fall from gate to gate is refused" do
    assert [precommit: 5, prepush: 50, nightly: 500] =
             Gate.profile!(precommit: 5, prepush: 50, nightly: 500)

    assert_raise ArgumentError, ~r/precommit <= prepush <= nightly/, fn ->
      Gate.profile!(precommit: 100, prepush: 50, nightly: 500)
    end
  end
end
