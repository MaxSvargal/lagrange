defmodule Lagrange.Repo.Migrations.SealWebhookSecrets do
  @moduledoc """
  Seals the webhook signing secrets stored in clear (`webhooks/FR-007`), one
  transaction per 1,000 rows; a second run finds nothing. A contraction: a
  release from before the secrets were declared reads the column as the
  secret itself and would sign with the sealed value (`deployment/FR-383`).
  """
  use Ecto.Migration

  Module.register_attribute(__MODULE__, :contraction, persist: true)
  @contraction true

  @disable_ddl_transaction true

  def up do
    _sealed = Lagrange.Webhooks.SealSecrets.run(repo())
    :ok
  end

  def down, do: :ok
end
