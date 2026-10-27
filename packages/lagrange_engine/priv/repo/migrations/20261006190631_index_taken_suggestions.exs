defmodule Lagrange.Repo.Migrations.IndexTakenSuggestions do
  @moduledoc """
  Indexes the sentences that took a suggestion set.

  `mix ash.codegen` also re-added `agent_runs`' route, plan and shape
  columns and indexes: the `20261006112213` snapshot had dropped them, while
  earlier migrations already create them. Only the index is new.
  """

  use Ecto.Migration

  def up do
    create index(:agent_messages, [:suggestion_id],
             name: "agent_messages_by_suggestion",
             where: "suggestion_id IS NOT NULL"
           )
  end

  def down do
    drop_if_exists index(:agent_messages, [:suggestion_id], name: "agent_messages_by_suggestion")
  end
end
