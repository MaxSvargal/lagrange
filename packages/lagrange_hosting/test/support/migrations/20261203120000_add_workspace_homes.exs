defmodule Lagrange.Hosting.TestSupport.Migrations.AddWorkspaceHomes do
  @moduledoc "The gateway each workspace lives on, for the package's suite (`sandbox/FR-1558`)."

  use Ecto.Migration

  def change do
    create table(:hosting_beam_workspace_homes, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:workspace, :text, null: false)
      add(:state, :text, null: false, default: "home")
      add(:moved_at, :utc_datetime_usec)

      add(:inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
      )

      add(:updated_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
      )

      add(
        :gateway_id,
        references(:hosting_beam_gateways,
          column: :id,
          name: "hosting_beam_workspace_homes_gateway_id_fkey",
          type: :uuid,
          prefix: "public",
          on_delete: :restrict
        ),
        null: false
      )
    end

    create unique_index(:hosting_beam_workspace_homes, [:workspace],
             name: "hosting_beam_workspace_homes_one_home_per_workspace_index"
           )
  end
end
