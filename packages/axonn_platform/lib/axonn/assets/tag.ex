defmodule Axonn.Assets.Tag do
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

  Unlike `Axonn.Assets.Asset`, whose create reads the project's owner. A tag
  points at nothing, so there is no second row whose owner could disagree with
  the caller's claim -- the tenant is the whole scope, and the equality check
  is the whole answer. The place both sides must be checked is the join; see
  `Axonn.Assets.AssetTag`.
  """
  use Ash.Resource,
    domain: Axonn.Assets,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource, Axonn.Resource.OperatorAccess]

  postgres do
    table("asset_tags_vocabulary")

    custom_indexes do
      index([:tenant_id, :id],
        name: "asset_tags_vocabulary_tenant_id_id_index",
        concurrently: true
      )
    end
  end

  policies do
    # The platform-admin bypass -- the "explicitly authorized admin path",
    # reachable only by an actor that names itself an admin
    # and never by ambient scope -- is prepended here by
    # `Axonn.Resource.OperatorAccess`. See that module for why it cannot be a
    # fragment, and `Axonn.Resource.OperatorAccessCaptureTest` for what moving
    # it out of this file is asserted to leave unchanged.
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # ⚠️ Caller input on both sides of the comparison is enough here: the
    # equality check is a hole only for a row that points at another owned row,
    # and this one points at nothing.
    policy action_type(:create) do
      authorize_if(Axonn.Assets.Checks.ClaimsOwnTenant)
    end

    policy action_type(:update) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:destroy) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  # This resource's rows belong to one tenant,
  # and the read policy above is the enforcement. The declaration is checked --
  # `Axonn.Resource.Verifiers.TenantIsolation` refuses to compile a resource
  # that claims this and has no policy a reader can grade as saying it.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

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
      key -- a tag row and its `Axonn.Assets.AssetTag` rows are one fact, and a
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

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
