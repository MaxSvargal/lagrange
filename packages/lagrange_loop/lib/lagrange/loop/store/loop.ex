defmodule Lagrange.Loop.Store.Loop do
  @moduledoc "One `mix lagrange.loop run` of a line of changes in one repository."
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("loops")
    repo(Lagrange.Loop.Repo)

    custom_indexes do
      index([:repo_root, :inserted_at], name: "loops_repo_root_inserted_at_index")
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every loop on the machine.")
    end

    create :start do
      description("Records a loop over a line of changes.")

      accept([
        :repo_root,
        :changes,
        :base,
        :worktree,
        :kind,
        :commit,
        :lock,
        :config,
        :code,
        :locks,
        :owner
      ])

      validate(Lagrange.Loop.Store.OutsideRehearsal)
      change(set_attribute(:phase, :boot))
      change(set_attribute(:phase_at, &DateTime.utc_now/0))
      change(Lagrange.Loop.Store.LoopMove)
    end

    create :refused do
      description("Records a refused start as `refused`; it takes no key (`coding-loop/FR-293`).")
      accept([:repo_root, :changes, :base])
      validate(Lagrange.Loop.Store.OutsideRehearsal)
      change(set_attribute(:outcome, :refused))
    end

    destroy :destroy do
      description("Removes a loop a rehearsal left behind (`coding-loop/FR-379`).")
      primary?(true)
    end

    update :phase do
      description("Records who is using the loop slot (coding-loop/FR-724).")
      accept([:phase, :phase_at])
      require_attributes([:phase, :phase_at])
    end

    update :place do
      description("Records the worktree the loop runs in, or the unit that runs it.")
      accept([:worktree, :owner])
    end

    update :rebase do
      description(
        "Moves the pinned base, and its settings hash, to the commit the branch now holds (`coding-loop/FR-298`)."
      )

      accept([:commit, :config])
    end

    update :unlock do
      description(
        "Releases the locks of a loop whose run made no progress within its lease (`coding-loop/FR-1957`)."
      )

      change(set_attribute(:locks, []))
    end

    update :relock do
      description(
        "Pins the lock hash whose dependencies the runner fetched (`coding-loop/FR-298`)."
      )

      accept([:lock])
    end

    update :finish do
      description("Records the loop's named outcome.")
      accept([:outcome])
      require_atomic?(false)
      change(Lagrange.Loop.Store.LoopMove)
      change(Lagrange.Loop.Store.Fence)
    end

    update :park do
      description("Parks a running loop on its waiting runs; it keeps its changes' keys.")
      argument(:epoch, :integer, allow_nil?: false)
      require_atomic?(false)
      change(Lagrange.Loop.Store.LoopMove)
      change(Lagrange.Loop.Store.Fence)
    end

    update :resume do
      description("Moves a waiting loop back to running for a delivered answer.")
      argument(:holder, :string, allow_nil?: false)
      require_atomic?(false)
      change(Lagrange.Loop.Store.LoopMove)
    end

    read :live do
      description("The loops of one repository with no outcome yet, oldest first.")
      argument(:repo_root, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root) and is_nil(outcome)))
      prepare(build(sort: [inserted_at: :asc]))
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
    attribute(:base, :string, public?: true)
    attribute(:worktree, :string, public?: true)

    attribute(:outcome, :atom,
      public?: true,
      constraints: [
        one_of: [
          :running,
          :waiting,
          :converged,
          :stalled,
          :refused,
          :failed,
          :stopped,
          :abandoned
        ]
      ]
    )

    attribute(:kind, :string, allow_nil?: false, default: "code", public?: true)
    attribute(:commit, :string, public?: true)
    attribute(:lock, :string, public?: true)
    attribute(:config, :string, public?: true)
    attribute(:code, :string, public?: true)
    attribute(:locks, {:array, :string}, allow_nil?: false, default: [], public?: true)
    attribute(:owner, :string, public?: true)

    attribute(:phase, :atom,
      constraints: [one_of: [:boot, :turn, :gate, :remote, :wait]],
      public?: true
    )

    attribute(:phase_at, :utc_datetime_usec, public?: true)
    attribute(:finished_at, :utc_datetime_usec, public?: true)
    create_timestamp(:inserted_at)
  end
end
