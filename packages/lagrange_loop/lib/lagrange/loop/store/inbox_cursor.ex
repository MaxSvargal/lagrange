defmodule Lagrange.Loop.Store.InboxCursor do
  @moduledoc """
  Where one client of an addressee stopped reading the inbox
  (`coding-loop/FR-1618`): the items it printed, each with the shape it
  had, kept in the store so a new session reads from there.
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("inbox_cursors")
    repo(Lagrange.Loop.Repo)
  end

  identities do
    identity(:client, [:repo_root, :addressee, :client])
  end

  actions do
    read :read do
      primary?(true)
      description("Every inbox cursor on the machine.")
    end

    destroy :destroy do
      primary?(true)
      description("Forgets a client's cursor.")
    end

    create :put do
      description("Sets the cursor of a client, replacing what it had seen.")
      accept([:repo_root, :addressee, :client, :seen])
      upsert?(true)
      upsert_identity(:client)
      upsert_fields([:seen, :seen_at])
      change(set_attribute(:seen_at, &DateTime.utc_now/0))
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:addressee, :string, allow_nil?: false, public?: true)
    attribute(:client, :string, allow_nil?: false, public?: true)
    attribute(:seen, :map, allow_nil?: false, default: %{}, public?: true)
    attribute(:seen_at, :utc_datetime_usec, public?: true)
  end
end
