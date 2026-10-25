defmodule Axonn.Assets.AssetTag do
  @moduledoc """
  One word applied to one asset.

  A resource rather than a `many_to_many` join, so attaching can be checked
  against the acting tenant on both sides (`Axonn.Assets.Checks.OwnsBothSides`).

  The join carries its own `tenant_id` so multitenancy has an attribute to key
  on. That this column, the asset's tenant and the tag's agree is enforced by
  the create policy alone; no database constraint can express it.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Axonn.Assets,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource, Axonn.Resource.TenantOwned, Axonn.Resource.OperatorAccess]

  postgres do
    table("asset_tag_attachments")

    custom_indexes do
      index([:asset_id], name: "asset_tag_attachments_asset_id_index", all_tenants?: true)
      index([:tag_id], name: "asset_tag_attachments_tag_id_index", all_tenants?: true)
    end

    references do
      reference(:asset, on_delete: :delete)
      reference(:tag, on_delete: :delete)
    end
  end

  policies do
    policy action_type(:create) do
      authorize_if(Axonn.Assets.Checks.OwnsBothSides)
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :asset_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :tag_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :asset, Axonn.Assets.Asset do
      source_attribute(:asset_id)
      attribute_writable?(false)
      define_attribute?(false)
      public?(true)
    end

    belongs_to :tag, Axonn.Assets.Tag do
      source_attribute(:tag_id)
      attribute_writable?(false)
      define_attribute?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      description("Every attachment the caller's tenant can see.")
      primary?(true)
    end

    create :attach do
      description("""
      Applies one of the tenant's words to one of its assets. Both sides are
      checked against the acting tenant (`assets/FR-007`).
      """)

      accept([:tenant_id, :asset_id, :tag_id])
    end

    destroy :detach do
      description("Removes the word from the asset, leaving both in place.")
      primary?(true)
    end
  end

  identities do
    # The same word twice on the same asset is one fact, not two.
    # No `pre_check_with`: it breaks atomic updates.
    identity(:one_attachment_per_pair, [:asset_id, :tag_id])
  end
end
