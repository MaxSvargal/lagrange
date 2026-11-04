defmodule Lagrange.Hosting.ApplicationSettingChange do
  @moduledoc """
  One change of an `Lagrange.Hosting.ApplicationSetting`: the value it replaced,
  the new one and who set it (`sandbox/FR-242/S1`). Owner-scoped like its setting.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("hosting_application_setting_changes")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_application_setting_changes_owner_ref_id_index",
        concurrently: true
      )

      index([:setting_id], name: "hosting_application_setting_changes_setting_id_index")
    end

    references do
      reference(:setting, on_delete: :delete)
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :from, :string do
      allow_nil?(true)
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute :to, :string do
      allow_nil?(true)
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute :changed_by, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :recorded_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end
  end

  relationships do
    belongs_to :setting, Lagrange.Hosting.ApplicationSetting do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every recorded change of a setting's value, across projects.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :record do
      description(
        "Records one change of a setting: its previous value, the new one and who made it."
      )

      accept([:setting_id, :owner_ref, :from, :to, :changed_by])
    end
  end
end
