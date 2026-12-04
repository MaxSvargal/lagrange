defmodule Lagrange.Loop.Store.LedgerEntry do
  @moduledoc """
  An entry of the orchestrator ledger (`coding-loop/FR-196`): a `lane`, a
  `merge`, a `decision` or a `plan` step of one repository, keyed by kind
  and key, a pointer of at most 280 characters with the person, surface
  and session that wrote it (`coding-loop/FR-197`) and its `rev`.
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("ledger_entries")
    repo(Lagrange.Loop.Repo)
  end

  identities do
    identity(:key, [:repo_root, :kind, :key])
  end

  actions do
    read :read do
      primary?(true)
      description("Every ledger entry on the machine.")
    end

    read :in_repo do
      description("The ledger entries of one repository, oldest first, then by kind and key.")
      argument(:repo_root, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root)))
      prepare(build(sort: [inserted_at: :asc, kind: :asc, key: :asc]))
    end

    create :write do
      description("Writes a new entry at rev 0.")
      accept([:repo_root, :kind, :key, :state, :text, :data, :person, :surface, :session])
      validate(Lagrange.Loop.Store.LedgerRule)
    end

    create :import do
      description("Writes an imported decision at rev 0 at the time of its source row.")
      accept([:repo_root, :kind, :key, :state, :text, :data, :person, :surface, :session])
      argument(:at, :utc_datetime_usec, allow_nil?: false)
      validate(Lagrange.Loop.Store.LedgerRule)

      change(fn changeset, _context ->
        at = Ash.Changeset.get_argument(changeset, :at)

        changeset
        |> Ash.Changeset.force_change_attribute(:inserted_at, at)
        |> Ash.Changeset.force_change_attribute(:updated_at, at)
      end)
    end

    update :revise do
      description("Rewrites an entry's state, text or data and raises its rev by 1.")
      accept([:state, :text, :data, :person, :surface, :session])
      require_atomic?(false)
      validate(Lagrange.Loop.Store.LedgerRule)

      change(fn changeset, _context ->
        Ash.Changeset.force_change_attribute(changeset, :rev, changeset.data.rev + 1)
      end)
    end

    destroy :destroy do
      description("Removes an entry.")
      primary?(true)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:kind, :string, allow_nil?: false, public?: true)
    attribute(:key, :string, allow_nil?: false, public?: true)
    attribute(:state, :string, public?: true)
    attribute(:text, :string, allow_nil?: false, public?: true, constraints: [trim?: false])
    attribute(:data, :map, allow_nil?: false, default: %{}, public?: true)
    attribute(:person, :string, allow_nil?: false, public?: true)
    attribute(:surface, :string, allow_nil?: false, default: "cli", public?: true)
    attribute(:session, :string, public?: true)
    attribute(:rev, :integer, allow_nil?: false, default: 0, public?: true)
    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end
end
