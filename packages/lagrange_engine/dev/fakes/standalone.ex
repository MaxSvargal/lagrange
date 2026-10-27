defmodule Lagrange.Engine.Standalone do
  @moduledoc """
  The host a build of the package alone compiles against (`engine/FR-450`):
  its consumption record, which `config :lagrange_engine, Lagrange.Engine, resources:` names
  when no host does.
  """
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Lagrange.Engine.Standalone.Consumption
  end
end

defmodule Lagrange.Engine.Standalone.Consumption do
  @moduledoc "A host consumption record as the engine's figures read it."
  use Ash.Resource,
    domain: Lagrange.Engine.Standalone,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "consumption_records"
    repo Lagrange.Resource.PlatformRepo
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
