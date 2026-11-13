defmodule Lagrange.Loop.Store.Item do
  @moduledoc """
  An inbox item (`coding-loop/FR-037`) with its addressee
  (`coding-loop/FR-054`): a question, a notice or a digest, its change
  and task, its reason, its evidence and the key that keeps it single.
  """
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("items")
    repo(Lagrange.Loop.Repo)
  end

  actions do
    read :read do
      primary?(true)
      description("Every inbox item on the machine.")
    end

    create :open do
      description("Opens an item.")
      accept([:repo_root, :kind, :addressee, :change, :task, :reason, :evidence, :key, :data])
      validate(Lagrange.Loop.Store.OutsideRehearsal)
    end

    destroy :destroy do
      description("Removes an item a rehearsal left behind (`coding-loop/FR-379`).")
      primary?(true)
    end

    update :close do
      description("Closes an item.")
      change(set_attribute(:closed_at, &DateTime.utc_now/0))
    end

    update :revise do
      description("Rewrites the reason of an open item that still holds.")
      accept([:reason])
    end

    update :fold do
      description(
        "Folds one more raise of an ask into its open item (`coding-loop/FR-363`): its reason and count."
      )

      accept([:reason, :data])
    end

    read :in_repo do
      description("The open items of one repository, oldest first.")
      argument(:repo_root, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root) and is_nil(closed_at)))
      prepare(build(sort: [inserted_at: :asc]))
    end

    read :keyed do
      description("The items of one repository with a key, open or closed.")
      argument(:repo_root, :string, allow_nil?: false)
      argument(:key, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root) and key == ^arg(:key)))
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:kind, :string, allow_nil?: false, public?: true)
    attribute(:addressee, :string, allow_nil?: false, public?: true)
    attribute(:change, :string, public?: true)
    attribute(:task, :string, public?: true)
    attribute(:reason, :string, allow_nil?: false, public?: true)
    attribute(:evidence, :string, public?: true)
    attribute(:key, :string, public?: true)
    attribute(:data, :map, allow_nil?: false, default: %{}, public?: true)
    attribute(:closed_at, :utc_datetime_usec, public?: true)
    create_timestamp(:inserted_at)
  end
end
