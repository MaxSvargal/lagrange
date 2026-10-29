defmodule Lagrange.Platform.Standalone do
  @moduledoc """
  The host a build of the package alone compiles against (`platform/FR-008`):
  the project an asset belongs to, which `config :lagrange_storage, Lagrange.Assets.Asset, project_resource:`
  names when no host does.
  """
  use Lagrange.Domain,
    ash: [validate_config_inclusion?: false],
    boundary: [top_level?: true, check: [in: false, out: false]]

  resources do
    resource Lagrange.Platform.Standalone.Project
  end

  @doc "The directory of the standalone host's migrations (`platform/FR-079`)."
  @spec migrations_path() :: Path.t()
  def migrations_path, do: Path.expand("migrations", __DIR__)
end

defmodule Lagrange.Platform.Standalone.Project do
  @moduledoc "A host project as an asset's relationship and policy read it: its id and owner."
  use Ash.Resource,
    domain: Lagrange.Platform.Standalone,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo]

  postgres do
    table "hosting_projects"
    migrate? false
  end

  attributes do
    uuid_v7_primary_key :id
    attribute :owner_ref, :string, public?: true, allow_nil?: false
    attribute :name, :string, public?: true, allow_nil?: false
  end

  actions do
    defaults [:read]

    create :create do
      accept [:owner_ref, :name]
    end
  end
end
