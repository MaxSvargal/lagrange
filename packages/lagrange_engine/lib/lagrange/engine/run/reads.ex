defmodule Lagrange.Engine.Run.Reads do
  @moduledoc """
  The run's reads, the indexes they scan, its aggregates and its calculation
  (`agents/FR-542`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Fragment,
    of: Ash.Resource,
    extensions: [AshPostgres.DataLayer]

  @thread_slot_states Lagrange.Engine.Run.Lifecycle.thread_slot_states()
  @executing_states Lagrange.Engine.Run.Lifecycle.executing_states()
  @terminal_states Lagrange.Engine.Run.Lifecycle.terminal_states()

  postgres do
    custom_indexes do
      index([:tenant_id, :id], name: "engine_runs_tenant_id_id_index", concurrently: true)

      # `engine/FR-557`: the runs of one subject, read by `Flow.runs_for/2`.
      index([:tenant_id, :subject_resource, :subject_id], name: "engine_runs_subject_index")

      index([:thread_id],
        name: "engine_runs_one_active_per_thread",
        unique: true,
        where: "state IN ('running', 'awaiting_input')",
        message: "this thread already has a run in progress"
      )

      # The sweeps `Lagrange.Engine.Workers.RunReconcileWorker` runs scan what is
      # **outstanding**, not what has accumulated.
      #
      # ⚠️ Without partial indexes each sweep scans every run ever executed, slowing
      # in proportion to success. These stay the size of the backlog, and lead with
      # `tenant_id` because a trigger's pass reads them per tenant holding work.
      index([:tenant_id, :state],
        name: "engine_runs_live",
        where: "state NOT IN ('completed', 'failed', 'cancelled', 'expired')",
        concurrently: true
      )

      # `agents/FR-291` `rerun_after_end`: an admission looks for the thread's
      # run that ended in the last ten minutes.
      index([:thread_id, :terminated_at], name: "engine_runs_thread_ended")

      # Admission reads this on every attempt at a waiting run; the backlog is
      # small and bounded by the cap, while the history is not.
      index([:tenant_id],
        name: "engine_runs_waiting",
        where: "state = 'admitted'"
      )

      # The other half of the counter (see `holds_tenant_slot?`). Scanned only
      # by the reconciler, which needs the exact set rather than a count it was
      # told.
      #
      # ⚠️ The column name is quoted: `?` is illegal in an unquoted identifier, and
      # the unquoted predicate passes every test but dies in the migration (`42601`).
      index([:tenant_id],
        name: "engine_runs_holding_slot",
        where: ~s("holds_tenant_slot?" = true)
      )

      # `:latest_for_thread` and `:latest_for_threads`.
      index([:thread_id, :inserted_at, :id], name: "engine_runs_by_thread_recent")
      index([:thread_id, :id], name: "engine_runs_thread_id_id_index", concurrently: true)

      # The stranding sweep's set: live runs only. Keyed on `tenant_id, id`, not `updated_at`,
      # so the updates that write `updated_at` stay heap-only; the read re-checks
      # `updated_at` on the heap over the handful of rows in flight.
      #
      # ⚠️ Only `state` is in the predicate. The held-sandbox check and the `NOT EXISTS`
      # clauses are the read's: a predicate that churns on the hot path costs the
      # writes it saves on the reads.
      index([:tenant_id, :id],
        name: "engine_runs_stranded_sweep",
        where: "state IN ('admitted', 'running', 'awaiting_input')",
        concurrently: true
      )

      # `:lapsed_stages` reads `stage_lease_expires_at < now()` over
      # running runs every minute; only running runs hold a lease. Keyed on
      # `tenant_id, id` so a lease renewal stays heap-only; the read re-checks
      # the lease on the heap.
      index([:tenant_id, :id],
        name: "engine_runs_stage_lease",
        where: "state = 'running'",
        concurrently: true
      )

      index([:inserted_at], name: "engine_runs_inserted_at")

      index([:id],
        name: "engine_runs_stage_lease_held",
        where: "stage_lease_holder IS NOT NULL",
        concurrently: true
      )

      index([:parent_run_id],
        name: "engine_runs_children",
        where: "parent_run_id IS NOT NULL"
      )

      # `agents/FR-393`: the admin reads one pipeline's runs at a time.
      index([:pipeline, :inserted_at],
        name: "engine_runs_pipeline_inserted_at_index",
        concurrently: true
      )

      index([:route, :inserted_at], name: "engine_runs_route_inserted_at")
      index([:route, :id], name: "engine_runs_route_id_index", concurrently: true)

      index([:experiment_arm_id],
        name: "engine_runs_experiment_arm",
        where: "experiment_arm_id IS NOT NULL"
      )
    end
  end

  preparations do
    prepare(Lagrange.Engine.Tenants.OnlyWhileActive, on: [:read, :action])
  end

  actions do
    action :performance, {:array, :map} do
      description("""
      Per group of the split, the runs created in
      `[from, to)`, how many completed, their terminal causes, tokens and cost
      per completed run, and failed chat turns. Rates of an empty group are
      nil, never 0.0. See `Lagrange.Engine.Performance`.
      """)

      argument(:from, :utc_datetime_usec)
      argument(:to, :utc_datetime_usec)
      argument(:split, :atom, constraints: [one_of: Lagrange.Engine.Performance.splits()])
      argument(:include_replays, :boolean, allow_nil?: false, default: false)
      argument(:pipeline, Lagrange.Engine.PipelineName)

      run(Lagrange.Engine.Performance.Runs)
    end

    read :read do
      description("Every run the caller's tenant can see.")
      primary?(true)
    end

    # What counts against a tenant's concurrent-run cap. A
    # run parked at a gate is deliberately **not** here -- see the attributes at
    # the top of this module.
    read :active do
      description("""
      Runs counting against a tenant's concurrent-run cap. A
      run parked at a gate is deliberately not here.
      """)

      filter(expr(state in ^@executing_states))
    end

    # What holds a thread's slot, which a parked run does. Separate from `:active`
    # because the two answer different questions.
    read :occupying_thread do
      description("""
      Runs holding a thread's slot, which a parked run does. Separate
      from `:active` because the two answer different questions, and one action
      answering both is how they came to disagree.
      """)

      filter(expr(state in ^@thread_slot_states))
    end

    read :for_thread do
      description("""
      Every run of one thread, oldest first.
      """)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(thread_id == ^arg(:thread_id)))
      prepare(build(sort: [id: :asc]))
    end

    # For every caller that only wants to know *what state the thread is in*.
    # Asking `:for_thread` and taking the last row would load every run of the
    # conversation, and in the transcript's case every run's events with it, to
    # read one field off one of them.
    #
    # ⚠️ The `sort` is the action: `limit(1)` without one has several answers.
    # `id` alone orders: a `uuid_v7_primary_key` is time-ordered.
    read :latest_for_thread do
      description("""
      The newest run of one thread, and nothing else. This is what a status probe
      asks: whether a run is in flight, what the rail should show, which run the
      transcript is following.
      """)

      get?(true)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(thread_id == ^arg(:thread_id)))
      prepare(build(sort: [id: :desc], limit: 1))
    end

    # `:latest_for_thread` over many threads in one statement, for the rail,
    # rather than once per conversation of every project. `DISTINCT ON
    # (thread_id)` keeps the first row of each thread under `distinct_sort`, the
    # same order and tiebreaker as the single-thread read, so the two cannot
    # disagree about which run is the newest.
    read :latest_for_threads do
      description("""
      The newest run of each of the given threads, one row per thread that has a
      run. A thread with none has no row. What a surface showing many
      conversations' status chips at once asks.
      """)

      argument :thread_ids, {:array, :uuid} do
        allow_nil?(false)
      end

      filter(expr(thread_id in ^arg(:thread_ids)))
      prepare(build(distinct: [:thread_id], distinct_sort: [id: :desc]))
    end

    # Everything a sweep must still consider.
    #
    # ⚠️ A third list on purpose: a run admitted and never started is in
    # neither `executing_states/0` nor `thread_slot_states/0`, and must go too.
    # `id` breaks a tie inside one microsecond: a `uuid_v7` is time-ordered.
    read :for_subject do
      description("""
      Every run admitted for one record, newest first (`engine/FR-557`).
      """)

      argument :subject_resource, :string do
        allow_nil?(false)
      end

      argument :subject_id, :string do
        allow_nil?(false)
      end

      filter(
        expr(subject_resource == ^arg(:subject_resource) and subject_id == ^arg(:subject_id))
      )

      prepare(build(sort: [inserted_at: :desc, id: :desc]))
    end

    read :children do
      description("The runs a flow run's `flow` steps started, oldest first.")

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(parent_run_id == ^arg(:run_id)))
      prepare(build(sort: [id: :asc]))
    end

    read :live do
      description("""
      Everything a sweep must still consider. A third list
      rather than a reuse of the executing or thread-slot states, and not an
      oversight: a run admitted and never started is in neither, so reusing either
      would leave exactly the runs that never got a chance to execute executing
      later.
      """)

      filter(expr(state not in ^@terminal_states))
      prepare(build(sort: [id: :asc]))
    end

    # The backstop for a deleted thread. `Lagrange.Engine.Changes.CancelThreadRuns` is
    # the fast path; this finds what it missed (a node that died mid-hook, or a
    # run admitted in the window before the hook ran).
    read :abandoned do
      description("""
      Runs left behind on a deleted thread. The backstop behind the hook
      that cancels them, finding what a node dying mid-hook, or a run admitted in
      the window after the delete committed, left over.
      """)

      filter(expr(state not in ^@terminal_states and thread.state == :deleted))

      # One tenant's runs per pass, for `:stranded`'s reason below.
      prepare(Lagrange.Engine.Run.Preparations.OnlyThePassTenant)

      # The `AshOban` trigger below streams
      # this action with `Ash.stream!/2`, which requires keyset pagination.
      pagination(keyset?: true, required?: false)
    end

    # Compaction's work list (`agents/FR-431`): finished runs, not yet archived,
    # whose thread has been idle since the cutoff. Idle is no run started or
    # ended, no message and no gate decided after it, and no run in flight.
    read :compactable do
      description("""
      Finished, unarchived runs whose thread has been idle since `idle_since`,
      for `Lagrange.Engine.Workers.CompactRunHistoryWorker`.
      """)

      argument :idle_since, :utc_datetime_usec do
        allow_nil?(false)
      end

      filter(
        expr(
          state in ^@terminal_states and is_nil(events_archived_at) and
            terminated_at < ^arg(:idle_since) and
            not exists(thread.runs.gates, decided_at >= ^arg(:idle_since)) and
            not exists(
              Lagrange.Engine.Message,
              thread_id == parent(thread_id) and inserted_at >= ^arg(:idle_since)
            )
        )
      )

      prepare({Lagrange.Engine.Run.Preparations.IdleThread, terminal_states: @terminal_states})
      pagination(keyset?: true, required?: false)
    end

    # The retention sweep's work list: a system read outside a tenant context,
    # taking the cutoff as an argument rather than computing it inside.
    read :with_expired_capture do
      description("""
      Runs whose kept raw stream is older than the cutoff, for the retention
      sweep to delete. Ages on creation, its id, rather than `terminated_at`: the
      file is written while the run is in flight, and a run that never reached a
      terminal state would otherwise keep its stream forever -- the one case the
      sweep exists to catch.
      """)

      argument :captured_before, :utc_datetime_usec do
        allow_nil?(false)
      end

      filter(expr(capture_raw_stream? == true))
      prepare({Lagrange.Engine.Run.Preparations.CreatedBefore, argument: :captured_before})
    end

    # A tenant's runs admitted and waiting for capacity, in
    # the order they were admitted. `Lagrange.Engine.Admission` picks from this,
    # and the sort is load-bearing -- the ring chooses a *thread*, and the run
    # it then takes is that thread's oldest.
    read :waiting_for_tenant do
      description("""
      A tenant's admitted runs waiting for capacity, in admission order. The sort is load-bearing: the ring picks a thread, and the run it
      then takes is that thread's oldest.
      """)

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and state == :admitted))
      prepare(build(sort: [id: :asc]))
    end

    # What the tenant's counter is checked against. See `holds_tenant_slot?`.
    read :slot_holders do
      description("""
      The runs a tenant's counter is checked against.
      """)

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and holds_tenant_slot? == true))
    end

    # The sweep's work list, and the definition of stranded: one filter that the
    # trigger, the index and the tests share.
    #
    # ⚠️ Not a loosening of `:abandoned` above, which asks whether the thread was
    # deleted: a run stranded on a LIVE thread is invisible to it.
    read :stranded do
      description("""
      Runs nothing can advance: a non-terminal state, no gate still open, no
      stage still running, no sandbox attached, and no movement since
      `stale_before`. The read is the definition -- a run it does not return is
      a run the platform considers healthy. A run whose gate is cancelled
      matches it: without this read it sits in `:awaiting_input` across
      reloads, with the studio reporting work in progress.
      """)

      # Pinned as an argument so one scan judges every row against ONE bound. The
      # default lets the trigger, which has no caller, supply it itself.
      argument :stale_before, :utc_datetime_usec do
        allow_nil?(false)
        default(&Lagrange.Engine.Run.default_stale_before/0)
      end

      # Pinned like `stale_before`, so one scan judges every row by one bound.
      argument :resume_allowance, :integer do
        allow_nil?(false)
        default(&Lagrange.Engine.Changes.SettleLapsedStage.resume_allowance/0)
      end

      # ⚠️ `updated_at`: every transition and write advances it, so a slow
      # but moving run is never stale.
      #
      # Each hold is a real holder: an open gate, an open stage (unless its lease
      # lapsed with no resumes left; an open stage with no lease still holds), an
      # attached sandbox, or a recent `RunEvent` row, which is how a streaming
      # design fan-out moves.
      #
      # ⚠️ The states are named, not "not terminal": PostgreSQL cannot prove
      # the two equal, so only the named list uses `engine_runs_stranded_sweep`.
      filter(
        expr(
          state in [:admitted, :running, :awaiting_input] and
            updated_at < ^arg(:stale_before) and
            not exists(gates, state == :open) and
            not (exists(stages, is_nil(finished_at)) and
                   not (not is_nil(stage_lease_holder) and stage_lease_expires_at < now() and
                          stage_resumes >= ^arg(:resume_allowance))) and
            not exists(events, inserted_at >= ^arg(:stale_before))
        )
      )

      prepare(build(sort: [updated_at: :asc]))
      prepare(Lagrange.Engine.Run.Preparations.NoSandboxHeld)

      # ⚠️ The trigger fans out per tenant and `gates` is tenant-filtered
      # inside each pass; the runs must be too, or another tenant's pass reads
      # this run's open gate as absent. See the module.
      prepare(Lagrange.Engine.Run.Preparations.OnlyThePassTenant)

      # The `AshOban` trigger streams this
      # action with `Ash.stream!/2`, which requires keyset pagination.
      pagination(keyset?: true, required?: false)
    end

    # The partial index `engine_runs_stage_lease` serves the
    # expiry.
    read :lapsed_stages do
      description("""
      Running runs whose stage lease ran out unrenewed: the process running
      the stage is gone. `:settle_lapsed_stage` resumes the stage or, with
      the resumes spent, strands the run.
      """)

      filter(
        expr(
          state == :running and not is_nil(stage_lease_holder) and
            stage_lease_expires_at < now()
        )
      )

      # The trigger fans out per tenant; see `:stranded`.
      prepare(Lagrange.Engine.Run.Preparations.OnlyThePassTenant)

      # The `AshOban` trigger streams this action, which requires keyset
      # pagination.
      pagination(keyset?: true, required?: false)
    end
  end

  aggregates do
    first :product_plan_ref, :artifacts, :ref do
      description("The plan revision the run works against, in the run's own read.")
      filter(expr(type == :product_plan))
      sort(id: :desc)
      authorize?(false)
    end

    first :settled_brief_content, :artifacts, :content do
      description("What the run's newest brief settled: brief, render, clients and items.")
      filter(expr(type == :settled_brief))
      sort(id: :desc)
      authorize?(false)
    end
  end

  calculations do
    calculate :kind, :atom, Lagrange.Engine.Run.Kind do
      public?(true)
    end
  end
end
