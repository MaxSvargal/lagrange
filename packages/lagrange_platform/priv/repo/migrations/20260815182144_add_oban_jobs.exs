defmodule Lagrange.Repo.Migrations.AddObanJobs do
  @moduledoc """
  Oban's job tables, in the **public** schema (002 T046).

  Job rows are control-plane data, not tenant data: a job names the tenant it is
  for in its args, and scope is rebuilt from those args on every attempt. Putting
  the queue inside a tenant schema would make cross-tenant scheduling impossible
  and would tie queue integrity to a tenant's lifecycle.
  """
  use Ecto.Migration

  def up do
    Oban.Migration.up(version: 14)
  end

  def down do
    Oban.Migration.down(version: 1)
  end
end
