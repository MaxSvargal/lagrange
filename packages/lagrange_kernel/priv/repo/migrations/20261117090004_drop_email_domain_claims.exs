defmodule Lagrange.Workspace.Repo.Migrations.DropEmailDomainClaims do
  @moduledoc """
  Drops the tables of email-domain joining, which the platform no longer
  offers. A contraction: no serving release reads either table.
  """

  use Ecto.Migration

  Module.register_attribute(__MODULE__, :contraction, persist: true)
  @contraction true

  def up do
    drop table(:email_domain_claims)

    drop table(:join_exclusions)
  end

  def down do
    :ok
  end
end
