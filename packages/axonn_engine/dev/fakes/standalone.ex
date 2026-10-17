defmodule Axonn.Engine.Standalone do
  @moduledoc """
  The host a build of the package alone compiles against (`agents/FR-450`):
  its project and consumption record, which `config :axonn_engine, Axonn.Engine, resources:` names
  when no host does.
  """
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Axonn.Engine.Standalone.Project
    resource Axonn.Engine.Standalone.Consumption
  end
end

defmodule Axonn.Engine.Standalone.Project do
  @moduledoc "A host project as the engine's relationships read it: its id and owner."
  use Ash.Resource,
    domain: Axonn.Engine.Standalone,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "hosting_projects"
    repo Axonn.Resource.PlatformRepo
    migrate? false
  end

  attributes do
    uuid_v7_primary_key :id
    attribute :owner_ref, :string, public?: true
  end

  actions do
    defaults [:read]
  end
end

defmodule Axonn.Engine.Standalone.Consumption do
  @moduledoc "A host consumption record as the engine's figures read it."
  use Ash.Resource,
    domain: Axonn.Engine.Standalone,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "consumption_records"
    repo Axonn.Resource.PlatformRepo
    migrate? false
  end

  attributes do
    uuid_v7_primary_key :id
    attribute :run_ref, :string, public?: true
    attribute :model_ref, :string, public?: true
    attribute :amount, :decimal, public?: true
    attribute :occurred_at, :utc_datetime_usec, public?: true
  end

  actions do
    defaults [:read]
  end
end
