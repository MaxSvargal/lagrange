defmodule Axonn.Platform.Standalone do
  @moduledoc """
  The host a build of the package alone compiles against (`platform/FR-008`):
  the project an asset belongs to, which `config :axonn_platform, Axonn.Assets.Asset, project_resource:`
  names when no host does.
  """
  use Axonn.Domain,
    ash: [validate_config_inclusion?: false],
    boundary: [top_level?: true, check: [in: false, out: false]]

  resources do
    resource Axonn.Platform.Standalone.Project
  end
end

defmodule Axonn.Platform.Standalone.Project do
  @moduledoc "A host project as an asset's relationship and policy read it: its id and owner."
  use Ash.Resource,
    domain: Axonn.Platform.Standalone,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo]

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
