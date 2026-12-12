defmodule Lagrange.Workspace.Repo.Migrations.BoundSessionClient do
  @moduledoc """
  Adds the client address and user agent a bound session bound from
  (`accounts/FR-072`). Existing rows keep `nil`.
  """

  use Ecto.Migration

  def up do
    alter table(:bound_sessions) do
      add :client_address, :text
      add :user_agent, :text
    end
  end

  def down do
    alter table(:bound_sessions) do
      remove :user_agent
      remove :client_address
    end
  end
end
