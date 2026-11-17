defmodule Lagrange.Loop.Store.Presence do
  @moduledoc """
  One running `mix lagrange.loop mcp` server (`coding-loop/FR-009`): the
  repository it serves, the host, OS process and Erlang process that run
  it, and the person it acts for.
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("presences")
    repo(Lagrange.Loop.Repo)
  end

  actions do
    read :read do
      description("Every server row on the machine.")
      primary?(true)
    end

    create :open do
      description("Records a server that started.")
      accept([:repo_root, :host, :os_pid, :pid, :person])
    end

    destroy :close do
      description("Removes the row of a server that ended.")
      primary?(true)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:host, :string, allow_nil?: false, public?: true)
    attribute(:os_pid, :string, allow_nil?: false, public?: true)
    attribute(:pid, :string, allow_nil?: false, public?: true)
    attribute(:person, :string, allow_nil?: false, public?: true)
    create_timestamp(:inserted_at)
  end
end
