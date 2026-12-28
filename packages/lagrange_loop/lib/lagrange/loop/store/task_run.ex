defmodule Lagrange.Loop.Store.TaskRun do
  @moduledoc """
  The run of one task (`coding-loop/FR-002`); its state moves through the
  state machine below, and a parked run holds its ask (`coding-loop/FR-005`).
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Loop.Store,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshStateMachine]

  postgres do
    table("task_runs")
    repo(Lagrange.Loop.Repo)

    custom_indexes do
      index([:repo_root, :state], name: "task_runs_repo_root_state_index")
      index([:loop_id, :inserted_at], name: "task_runs_loop_id_inserted_at_index")
      index([:change, :state], name: "task_runs_change_state_index")
    end
  end

  state_machine do
    initial_states([:running])
    default_initial_state(:running)

    transitions do
      transition(:park, from: :running, to: :waiting)
      transition(:hold, from: :running, to: :waiting)
      transition(:resume, from: :waiting, to: :running)
      transition(:converge, from: :running, to: :converged)
      transition(:stall, from: :running, to: :stalled)
      transition(:refuse, from: :running, to: :refused)
      transition(:fault, from: [:running, :waiting], to: :failed)
      transition(:abandon, from: :waiting, to: :abandoned)
    end
  end

  changes do
    change(Lagrange.Loop.Store.Fence, on: [:create, :update])
  end

  actions do
    read :read do
      primary?(true)
      description("Every task run on the machine.")
    end

    create :start do
      description("Starts the run of one task.")
      accept([:loop_id, :repo_root, :change, :task, :branch, :session_id, :model, :radius])
      validate(Lagrange.Loop.Store.OutsideRehearsal)
    end

    destroy :destroy do
      description("Removes a task run a rehearsal left behind (`coding-loop/FR-379`).")
      primary?(true)
    end

    update :park do
      description("Parks the task on an ask a person answers.")
      accept([:ask, :ref, :session_id, :kind])
      change(transition_state(:waiting))
      change({Lagrange.Loop.Store.Announce, on: :park})
      require_atomic?(false)
    end

    update :hold do
      description(
        "Holds the task on a wait that lifts by itself, with no ask (`coding-loop/FR-779`)."
      )

      accept([:ref, :session_id])
      change(transition_state(:waiting))
      change(set_attribute(:ask, nil))
      require_atomic?(false)
    end

    update :settle_hold do
      description(
        "Turns a waiting run's ask into a hold that lifts by itself (`coding-loop/FR-1931`)."
      )

      change(set_attribute(:ask, nil))
      require_atomic?(false)
    end

    update :note_session do
      description("Records the session of the running task's last turn (`coding-loop/FR-287`).")
      accept([:session_id])
      require_atomic?(false)
    end

    update :resume do
      description("Resumes a parked task with a person's answer.")
      change(transition_state(:running))
      change({Lagrange.Loop.Store.Announce, on: :resume})
      require_atomic?(false)
    end

    update :converge do
      description("Closes the task: its check passed and its commit is on the branch.")
      accept([:session_id])
      change(transition_state(:converged))
      require_atomic?(false)
    end

    update :stall do
      description("Ends the task as stalled.")
      accept([:ask])
      change(transition_state(:stalled))
      require_atomic?(false)
    end

    update :refuse do
      description("Ends the task as refused for gaming.")
      accept([:ask])
      change(transition_state(:refused))
      require_atomic?(false)
    end

    update :fault do
      description("Ends the task on a harness fault.")
      accept([:ask])
      change(transition_state(:failed))
      change({Lagrange.Loop.Store.Announce, on: :fault})
      require_atomic?(false)
    end

    update :abandon do
      description(
        "Ends a waiting run no host can take up again, its ask closed (`coding-loop/FR-2237`)."
      )

      accept([:ask])
      change(transition_state(:abandoned))
      require_atomic?(false)
    end

    read :in_repo do
      description("The task runs of one repository whose id starts with `prefix`, oldest first.")
      argument(:repo_root, :string, allow_nil?: false)
      argument(:prefix, :string, constraints: [match: ~r/^[0-9a-f-]*$/])
      filter(expr(repo_root == ^arg(:repo_root)))
      filter(expr(is_nil(^arg(:prefix)) or fragment("?::text LIKE ? || '%'", id, ^arg(:prefix))))
      prepare(build(sort: [inserted_at: :asc]))
    end

    read :loop_held do
      description(
        "The newest running, waiting or converged run of each task of one change not in `ticked` (`coding-loop/FR-241`)."
      )

      argument(:change, :string, allow_nil?: false)
      argument(:ticked, {:array, :string}, default: [])

      filter(
        expr(
          change == ^arg(:change) and state in [:running, :waiting, :converged] and
            task not in ^arg(:ticked)
        )
      )

      prepare(
        build(
          distinct: [:task],
          distinct_sort: [task: :asc, inserted_at: :desc],
          sort: [task: :asc],
          limit: 200
        )
      )
    end

    read :of_loop do
      description("The task runs of one loop, oldest first.")
      argument(:loop_id, :uuid, allow_nil?: false)
      filter(expr(loop_id == ^arg(:loop_id)))
      prepare(build(sort: [inserted_at: :asc]))
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:loop_id, :uuid, allow_nil?: false, public?: true)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:change, :string, allow_nil?: false, public?: true)
    attribute(:task, :string, allow_nil?: false, public?: true)
    attribute(:branch, :string, allow_nil?: false, public?: true)
    attribute(:session_id, :string, public?: true)
    attribute(:model, :string, public?: true)

    attribute(:radius, :atom,
      public?: true,
      constraints: [one_of: [:contained, :coupled, :critical]]
    )

    attribute(:ask, :string, public?: true)

    attribute(:kind, :string,
      public?: true,
      description:
        "The park's kind (`coding-loop/FR-792`): harness, base_moved, stale_approval, wall_time (`coding-loop/FR-803`), heavy_run (`coding-loop/FR-1511`), red_main (`coding-loop/FR-10187`) or agent.",
      constraints: [
        match:
          ~r/^(harness|base_moved|stale_approval|wall_time|heavy_run|red_main|agent|deps_behind_lock|slot_owner|disk_floor|host_load)$/
      ]
    )

    attribute(:ref, :string, public?: true)
    create_timestamp(:inserted_at)
  end

  @no_ask "the run waits with no recorded ask"

  @doc "The ask `run` waits on, trimmed, or `#{@no_ask}` when it is blank."
  @spec asked(%{ask: String.t() | nil}) :: String.t()
  def asked(%{ask: ask}) do
    case String.trim(ask || "") do
      "" -> @no_ask
      text -> text
    end
  end
end
