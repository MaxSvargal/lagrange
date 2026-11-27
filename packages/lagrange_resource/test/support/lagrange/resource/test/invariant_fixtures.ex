defmodule Lagrange.Resource.Test.InvariantFixtures.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule Lagrange.Resource.Test.InvariantFixtures.Keys do
  @moduledoc false
  def payer(_result, changeset), do: [changeset.arguments.payer_id]
end

defmodule Lagrange.Resource.Test.InvariantFixtures.Grant do
  @moduledoc "A billing-grant-shaped resource whose draws may not overdraw it."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.InvariantFixtures.Domain,
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource.Invariants]

  postgres do
    table("invariant_grants")
    repo(Lagrange.Resource.TestRepo)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :string, allow_nil?: false, public?: true)
    attribute(:credits_left, :integer, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: [:credits_left]])

    update :draw do
      argument(:credits, :integer, allow_nil?: false)
      change(atomic_update(:credits_left, expr(credits_left - ^arg(:credits))))
    end

    update :pay_from do
      require_atomic?(false)
      argument(:credits, :integer, allow_nil?: false)
      argument(:payer_id, :uuid, allow_nil?: false)
      change(atomic_update(:credits_left, expr(credits_left + ^arg(:credits))))

      change(
        after_action(fn %{arguments: %{payer_id: id, credits: credits}}, grant, _context ->
          payer = Ash.get!(__MODULE__, id, tenant: grant.tenant_id)
          left = payer.credits_left - credits
          Ash.Seed.update!(payer, %{credits_left: left}, tenant: grant.tenant_id)
          {:ok, grant}
        end)
      )
    end

    update :draw_in_memory do
      require_atomic?(false)
      argument(:credits, :integer, allow_nil?: false)

      change(fn changeset, _context ->
        left = changeset.data.credits_left - changeset.arguments.credits
        Ash.Changeset.force_change_attribute(changeset, :credits_left, left)
      end)
    end
  end

  invariants do
    invariant(:never_overdrawn,
      holds: expr(credits_left >= 0),
      after: [:draw, :draw_in_memory],
      enforce: :refuse,
      explain: "This grant has no credits left."
    )

    invariant(:payer_never_overdrawn,
      holds: expr(credits_left >= 0),
      after: [:pay_from],
      keys: {Lagrange.Resource.Test.InvariantFixtures.Keys, :payer},
      enforce: :refuse,
      explain: "The payer has no credits left."
    )
  end
end

defmodule Lagrange.Resource.Test.InvariantFixtures.FailLater do
  @moduledoc "Fails the action after every other hook, when its `fails?` argument says so."
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, record ->
      if Ash.Changeset.get_argument(changeset, :fails?),
        do: {:error, "a later hook failed"},
        else: {:ok, record}
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end

defmodule Lagrange.Resource.Test.InvariantFixtures.SettledGrant do
  @moduledoc "A grant whose tenant decides: `a` accepts a shortfall, `b` refuses it, `c` checks nothing."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.InvariantFixtures.Domain,
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource.Invariants]

  alias Lagrange.Resource.Test.InvariantFixtures.Setting

  postgres do
    table("invariant_grants")
    repo(Lagrange.Resource.TestRepo)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :string, allow_nil?: false, public?: true)
    attribute(:credits_left, :integer, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: [:credits_left]])

    update :draw do
      argument(:credits, :integer, allow_nil?: false)
      argument(:fails?, :boolean, default: false)
      change(atomic_update(:credits_left, expr(credits_left - ^arg(:credits))))
    end
  end

  changes do
    change({Lagrange.Resource.Test.InvariantFixtures.FailLater, []}, on: [:update])
  end

  invariants do
    invariant(:settled,
      holds: expr(credits_left >= 0),
      after: [:draw],
      enforce: {Setting, :enforcement},
      explain: "No credits left."
    )
  end
end

defmodule Lagrange.Resource.Test.InvariantFixtures.Setting do
  @moduledoc false
  def enforcement("a", %{name: :settled}), do: :report
  def enforcement("b", %{name: :settled}), do: :refuse
  def enforcement("c", %{name: :settled}), do: :off
end

defmodule Lagrange.Resource.Test.InvariantFixtures.Sink do
  @moduledoc "Sends each issue to the process that ran the action."
  @behaviour Lagrange.Resource.Invariants.Sink

  @impl true
  def report(issue), do: send(self(), {:issue, issue})
end

defmodule Lagrange.Resource.Test.InvariantFixtures.History do
  @moduledoc "A scan that names one position of the history the settled grants have."
  @behaviour Lagrange.Resource.Invariants.Scan

  @impl true
  def violations(%{name: :never_at_seven}, _tenant, keys) do
    require Ash.Query

    Lagrange.Resource.Test.InvariantFixtures.ScannedGrant
    |> Ash.Query.filter(credits_left == 7)
    |> Ash.read!()
    |> Enum.filter(&(keys == :all or &1.id in keys))
    |> Enum.map(&%{key: &1.id, values: %{"position" => 7}})
  end
end

defmodule Lagrange.Resource.Test.InvariantFixtures.ScannedGrant do
  @moduledoc "A grant with a condition over its history, whose tenant is a plain column."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.InvariantFixtures.Domain,
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource.Invariants]

  postgres do
    table("invariant_grants")
    repo(Lagrange.Resource.TestRepo)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :string, allow_nil?: false, public?: true)
    attribute(:credits_left, :integer, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: :*, update: :*])
  end

  invariants do
    invariant(:never_at_seven,
      holds: expr(credits_left >= 0),
      after: [:update],
      enforce: :refuse,
      scan: Lagrange.Resource.Test.InvariantFixtures.History,
      explain: "Seven is not a balance."
    )
  end
end

defmodule Lagrange.Resource.Test.InvariantFixtures.Strip do
  @moduledoc "Removes the attached checks, as a resource that lost them would be."
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.Invariants.Check
  alias Spark.Dsl.Transformer

  @impl true
  def after?(_transformer), do: true

  @impl true
  def transform(dsl) do
    dsl =
      dsl
      |> Transformer.get_entities([:actions])
      |> Enum.filter(&(Map.get(&1, :changes, []) != []))
      |> Enum.reduce(dsl, fn action, dsl ->
        kept = Enum.reject(action.changes, &match?(%{change: {Check, _opts}}, &1))

        Transformer.replace_entity(
          dsl,
          [:actions],
          %{action | changes: kept},
          &(is_map_key(&1, :type) and &1.name == action.name)
        )
      end)

    {:ok, dsl}
  end
end

defmodule Lagrange.Resource.Test.InvariantFixtures.Stripped do
  @moduledoc false
  use Spark.Dsl.Extension, transformers: [Lagrange.Resource.Test.InvariantFixtures.Strip]
end

defmodule Lagrange.Resource.Test.InvariantFixtures.StrippedGrant do
  @moduledoc "A grant whose check the test extension removes."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.InvariantFixtures.Domain,
    data_layer: AshPostgres.DataLayer,
    extensions: [
      Lagrange.Resource.Invariants,
      Lagrange.Resource.Test.InvariantFixtures.Stripped
    ]

  postgres do
    table("invariant_grants")
    repo(Lagrange.Resource.TestRepo)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :string, allow_nil?: false, public?: true)
    attribute(:credits_left, :integer, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read])

    update :draw do
      argument(:credits, :integer, allow_nil?: false)
      change(atomic_update(:credits_left, expr(credits_left - ^arg(:credits))))
    end
  end

  invariants do
    invariant(:never_overdrawn,
      holds: expr(credits_left >= 0),
      after: [:draw],
      enforce: :refuse,
      explain: "This grant has no credits left."
    )
  end
end

defmodule Lagrange.Resource.Test.InvariantFixtures.Inputs do
  @moduledoc "What the kit's suites give it: tenants, and a payer for a draw."

  alias Lagrange.Resource.Test.InvariantFixtures.Grant

  def tenant, do: "a"
  def refusing, do: "b"

  def pay_from(_rows, inputs) do
    payer = %{tenant_id: tenant(), credits_left: rem(inputs.credits, 50)}
    %{credits: abs(inputs.credits), payer_id: Ash.Seed.seed!(Grant, payer, tenant: tenant()).id}
  end
end
