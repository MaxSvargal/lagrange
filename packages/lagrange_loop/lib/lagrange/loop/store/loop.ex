defmodule Lagrange.Loop.Store.Loop do
  @moduledoc "One `mix lagrange.loop run` of a line of changes in one repository."
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("loops")
    repo(Lagrange.Loop.Repo)
  end

  actions do
    read :read do
      primary?(true)
      description("Every loop on the machine.")
    end

    create :start do
      description("Records a loop over a line of changes.")
      accept([:repo_root, :changes, :base, :worktree])
    end

    update :place do
      description("Records the worktree the loop runs in.")
      accept([:worktree])
    end

    update :finish do
      description("Records the loop's named outcome.")
      accept([:outcome])
    end

    read :in_repo do
      description("The loops of one repository whose id starts with `prefix`, newest first.")
      argument(:repo_root, :string, allow_nil?: false)
      argument(:prefix, :string, constraints: [match: ~r/^[0-9a-f-]*$/])
      filter(expr(repo_root == ^arg(:repo_root)))
      filter(expr(is_nil(^arg(:prefix)) or fragment("?::text LIKE ? || '%'", id, ^arg(:prefix))))
      prepare(build(sort: [inserted_at: :desc]))
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:changes, {:array, :string}, allow_nil?: false, public?: true)
    attribute(:base, :string, allow_nil?: false, public?: true)
    attribute(:worktree, :string, public?: true)
    attribute(:outcome, :atom, public?: true)
    create_timestamp(:inserted_at)
  end
end
