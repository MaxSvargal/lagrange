defmodule Lagrange.Loop.Store.Event do
  @moduledoc "One step or verdict of a loop (`coding-loop/FR-006`)."
  @moduledoc tier: :internal
  use Ash.Resource, domain: Lagrange.Loop.Store, data_layer: AshPostgres.DataLayer

  postgres do
    table("events")
    repo(Lagrange.Loop.Repo)

    custom_indexes do
      index([:repo_root, :change, :task, :seq], name: "events_repo_root_change_task_seq_index")
      index([:repo_root, :kind, :inserted_at], name: "events_repo_root_kind_inserted_at_index")
      index([:inserted_at], name: "events_inserted_at_index")
      index([:loop_id, :seq], name: "events_loop_id_seq_index")

      index([:task_run_id, :seq],
        name: "events_task_run_id_seq_index",
        where: "task_run_id IS NOT NULL"
      )
    end
  end

  changes do
    change(Lagrange.Loop.Store.Fence, on: [:create])
  end

  actions do
    read :read do
      primary?(true)
      description("Every recorded step and verdict on the machine.")
    end

    create :record do
      description("Records one step or verdict.")
      accept([:loop_id, :task_run_id, :repo_root, :change, :task, :kind, :data])
      validate(Lagrange.Loop.Store.OutsideRehearsal)
    end

    destroy :destroy do
      description("Removes an event a rehearsal left behind (`coding-loop/FR-379`).")
      primary?(true)
    end

    read :of_loop do
      description("The events of one loop, in order.")
      argument(:loop_id, :uuid, allow_nil?: false)
      filter(expr(loop_id == ^arg(:loop_id)))
      prepare(build(sort: [seq: :asc]))
    end

    read :overflows_of_run do
      description("The overflow events of one task run, in order.")
      argument(:task_run_id, :uuid, allow_nil?: false)
      filter(expr(task_run_id == ^arg(:task_run_id) and kind == "overflow"))
      prepare(build(sort: [seq: :asc]))
    end

    read :refusals_of_run do
      description(
        "The verdict events that parked one task run on a commit the repository's hook refused (`coding-loop/FR-606`), in order."
      )

      argument(:task_run_id, :uuid, allow_nil?: false)

      filter(
        expr(
          task_run_id == ^arg(:task_run_id) and kind == "verdict" and
            fragment("(?->>'commit_refused') = 'true'", data)
        )
      )

      prepare(build(sort: [seq: :asc]))
    end

    read :repairs_of_task do
      description("The `finish_repair` events of one task of one change of one loop, in order.")
      argument(:loop_id, :uuid, allow_nil?: false)
      argument(:change, :string, allow_nil?: false)
      argument(:task, :string, allow_nil?: false)

      filter(
        expr(
          loop_id == ^arg(:loop_id) and change == ^arg(:change) and task == ^arg(:task) and
            kind == "finish_repair"
        )
      )

      prepare(build(sort: [seq: :asc]))
    end

    read :failed_checks_of_task do
      description(
        "The `check_failed` events of one task of one change of one repository, in order (`coding-loop/FR-2157`)."
      )

      argument(:repo_root, :string, allow_nil?: false)
      argument(:change, :string, allow_nil?: false)
      argument(:task, :string, allow_nil?: false)

      filter(
        expr(
          repo_root == ^arg(:repo_root) and change == ^arg(:change) and task == ^arg(:task) and
            kind == "check_failed"
        )
      )

      prepare(build(sort: [seq: :asc]))
    end

    read :sized_closes_in_repo do
      description(
        "The last 200 `closed` events of one repository that record a size, newest first (`coding-loop/FR-052`)."
      )

      argument(:repo_root, :string, allow_nil?: false)

      filter(
        expr(
          repo_root == ^arg(:repo_root) and kind == "closed" and
            fragment(
              "jsonb_typeof(?->'size') = 'number' and (?->>'size')::numeric > 0",
              data,
              data
            )
        )
      )

      prepare(build(sort: [seq: :desc], limit: 200))
    end

    read :in_repo do
      description("The events of one repository, in order.")
      argument(:repo_root, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root)))
      prepare(build(sort: [seq: :asc]))
    end

    read :last_of_kind do
      description("The newest event of one kind in one repository (`coding-loop/FR-10318`).")
      argument(:repo_root, :string, allow_nil?: false)
      argument(:kind, :string, allow_nil?: false)
      filter(expr(repo_root == ^arg(:repo_root) and kind == ^arg(:kind)))
      prepare(build(sort: [inserted_at: :desc, seq: :desc], limit: 1))
    end
  end

  attributes do
    integer_primary_key(:seq)
    attribute(:loop_id, :uuid, public?: true)
    attribute(:task_run_id, :uuid, public?: true)
    attribute(:repo_root, :string, allow_nil?: false, public?: true)
    attribute(:change, :string, public?: true)
    attribute(:task, :string, public?: true)
    attribute(:kind, :string, allow_nil?: false, public?: true)
    attribute(:data, :map, allow_nil?: false, default: %{}, public?: true)
    create_timestamp(:inserted_at)
  end
end
