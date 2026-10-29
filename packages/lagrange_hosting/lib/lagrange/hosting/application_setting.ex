defmodule Lagrange.Hosting.ApplicationSetting do
  @moduledoc """
  One named, readable value a project's application reads at runtime
  (`sandbox/FR-242`), delivered beside its secrets by
  `Lagrange.Hosting.ApplicationEnv`. Owner-scoped like `ApplicationSecret`; every
  change is kept as an `Lagrange.Hosting.ApplicationSettingChange`.
  """
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.Effects]

  require Ash.Query

  alias Lagrange.Hosting.ApplicationSecret.Changes
  alias Lagrange.Hosting.ApplicationSecret.Effects
  alias Lagrange.Hosting.ApplicationSettingChange

  @platform_prefix Lagrange.Hosting.ApplicationSecret.platform_prefix()

  postgres do
    table("hosting_application_settings")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_application_settings_owner_ref_id_index",
        concurrently: true
      )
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

  effects do
    effect(:refresh_workspaces,
      on: [:declare, :put],
      run: Effects.RefreshWorkspaces,
      key: &Effects.write_key/1,
      payload: &Effects.project/1
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
      constraints(match: ~r/^[A-Z_][A-Z0-9_]*$/, trim?: false)
    end

    attribute :value, :string do
      description("Nil until someone sets it; the application then reads `default`.")
      allow_nil?(true)
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute :default, :string do
      allow_nil?(true)
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute :changed_by, :string do
      description("`person:<id>` or `run:<id>:<role>`; nil while only declared.")
      allow_nil?(true)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every declared setting, across projects; policies narrow it to the actor's.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :for_project do
      description("The settings one project declares, by name.")

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
      prepare(build(sort: [name: :asc]))
    end

    create :declare do
      description("Records a declared setting and its default; a value already set is kept.")
      accept([:default])
      upsert?(true)
      upsert_identity(:unique_setting)
      upsert_fields([:default])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      argument :name, :string do
        allow_nil?(false)
        constraints(trim?: false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(set_attribute(:name, arg(:name)))
      change(Changes.OwnFromProject)
      validate({Lagrange.Hosting.ApplicationSetting.Validations.NotASecret, []})
    end

    update :put do
      description("Changes the value, recording the previous one and who changed it.")
      accept([:value])
      require_atomic?(false)

      argument :changed_by, :string do
        allow_nil?(false)
      end

      change(set_attribute(:changed_by, arg(:changed_by)))
      change({Lagrange.Hosting.ApplicationSetting.Changes.RecordChange, []})
    end
  end

  identities do
    identity(:unique_setting, [:project_ref, :name])
  end

  validations do
    validate(
      fn changeset, _context ->
        case Ash.Changeset.get_attribute(changeset, :name) do
          @platform_prefix <> _rest ->
            {:error,
             field: :name,
             message:
               "names beginning with #{@platform_prefix} are the platform's own; " <>
                 "choose another name"}

          _other ->
            :ok
        end
      end,
      on: [:create]
    )
  end

  @doc "The value the application reads: the one set, else the default."
  @spec effective(t()) :: String.t() | nil
  def effective(%__MODULE__{value: nil, default: default}), do: default
  def effective(%__MODULE__{value: value}), do: value

  @doc "The setting's changes, oldest first, as `%{from:, to:, changed_by:}`."
  @spec history(t()) :: [map()]
  def history(%__MODULE__{id: id}) do
    ApplicationSettingChange
    |> Ash.Query.filter(setting_id == ^id)
    |> Ash.Query.sort(recorded_at: :asc, id: :asc)
    |> Ash.read!(authorize?: false)
    |> Enum.map(&Map.take(&1, [:from, :to, :changed_by]))
  end
end
