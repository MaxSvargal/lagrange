defmodule Lagrange.Resource.Test.Invariants.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule Lagrange.Resource.Test.Invariants.Keys do
  @moduledoc false
  def payer(_result, changeset), do: [changeset.arguments.payer_id]
end

defmodule Lagrange.Resource.Test.Invariants.Grant do
  @moduledoc "A billing-grant-shaped resource whose draws may not overdraw it."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.Invariants.Domain,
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
      keys: {Lagrange.Resource.Test.Invariants.Keys, :payer},
      enforce: :refuse,
      explain: "The payer has no credits left."
    )
  end
end
