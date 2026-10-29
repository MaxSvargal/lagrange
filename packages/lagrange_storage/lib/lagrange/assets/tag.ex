defmodule Lagrange.Assets.Tag do
  @moduledoc """
  A word a person applies to their own assets.

  ## ⚠️ Nothing in the platform reads this to decide anything

  Not what may be stored, not who may read it, not what an agent is given, not
  how anything is billed. That is the requirement, and it is stated as a
  prohibition because the failure it forbids is attractive: a tag named
  `uploaded` sitting beside an `origin` of `:uploaded` invites exactly one
  clever query, and the moment one exists the person's vocabulary has become a
  control surface they did not agree to operate. `assets/FR-007/S2` is the
  oracle for that sentence -- an asset carrying a tag whose name matches a
  provenance value behaves identically to the untagged case.

  ## The scope is the tenant, not the project

  So one word can be applied across a tenant's projects, which is
  `assets/FR-007` in as many words. The identity is therefore on
  `(tenant_id, name)` and not on anything narrower.

  ## No ownership check on create

  Unlike `Lagrange.Assets.Asset`, whose create reads the project's owner. A tag
  points at nothing, so there is no second row whose owner could disagree with
  the caller's claim -- the tenant is the whole scope, and the equality check
  is the whole answer. The place both sides must be checked is the join; see
  `Lagrange.Assets.AssetTag`.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Assets,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [
      Lagrange.Resource,
      Lagrange.Resource.TenantOwned,
      Lagrange.Resource.OperatorAccess
    ]

  postgres do
    table("asset_tags_vocabulary")
  end

  policies do
    # ⚠️ Caller input on both sides of the comparison is enough here: the
    # equality check is a hole only for a row that points at another owned row,
    # and this one points at nothing.
    policy action_type(:create) do
      authorize_if(Lagrange.Assets.Checks.ClaimsOwnTenant)
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, max_length: 64, trim?: true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      description("Every tag the caller's tenant has defined.")
      primary?(true)
    end

    create :create_tag do
      description("Defines a word for this tenant's own use (`assets/FR-007`).")
      accept([:tenant_id])

      argument :name, :string do
        allow_nil?(false)
        constraints(min_length: 1, max_length: 64, trim?: true)
      end

      change(set_attribute(:name, arg(:name)))
    end

    update :rename do
      description("Changes what the word is, leaving every attachment intact.")
      accept([])

      argument :name, :string do
        allow_nil?(false)
        constraints(min_length: 1, max_length: 64, trim?: true)
      end

      change(set_attribute(:name, arg(:name)))
    end

    destroy :delete_tag do
      description("""
      Removes the word. ⚠️ Its attachments go with it, by the join's foreign
      key -- a tag row and its `Lagrange.Assets.AssetTag` rows are one fact, and a
      surviving attachment naming a tag that no longer exists is a row nothing
      can render.
      """)

      primary?(true)
    end
  end

  identities do
    # One word means one row per tenant. ⚠️ Not `all_tenants?: true`: unlike a
    # `run_id`, a tag *name* is a word two tenants will both use.
    #
    # ⚠️ No `pre_check_with`: it breaks atomic
    # updates, and a check-then-act races where the database cannot.
    identity(:one_row_per_word, [:tenant_id, :name])
  end
end
