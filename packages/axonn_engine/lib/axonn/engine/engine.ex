defmodule Axonn.Engine do
  @moduledoc """
  Threads, runs and their stages -- the durable record of agent execution.

  ## Placement

  These rows live in the **platform database, not a tenant schema**: admission
  counts a tenant's active runs, the reconciler sweeps runs with no tenant
  context, and fairness compares threads across a tenant. Tenant isolation
  therefore rests on **policy rather than placement**, so every policy here is
  load-bearing, as in metering and sandboxes.

  ## ⚠️ `context(:tenant_id)`, not `actor(:tenant_id)`

  `Axonn.Scope`'s `Ash.Scope.ToOpts` always supplies `:tenant_id` in the
  context. The **actor** is `conn.assigns.current_user`, which nothing sets
  yet, so `^actor(:tenant_id)` is `nil` for every caller: a policy written that
  way refuses everything, invisibly while platform code passes
  `authorize?: false`. When end-user identity lands, actor and scope tenants
  must agree, and that is for it to assert.

  ## Callers never hand-build changesets

  The code interfaces below are the whole public surface; a caller reaching for
  `Ash.Changeset.for_create/3` here has put business logic outside an action.
  """
  use Ash.Domain, extensions: [AshJsonApi.Domain]

  resources do
    resource Axonn.Engine.Thread do
      define(:open_thread, action: :open, args: [:tenant_id, :project_id])

      define(:open_fork,
        action: :fork,
        args: [:tenant_id, :project_id, :source_thread_id, :source_run_id]
      )

      define(:get_thread, action: :read, get_by: [:id])
      define(:list_threads, action: :read)
      define(:list_active_threads, action: :active)
      # Mirrors `list_events_for_run`'s entry shape.
      define(:list_threads_for_project, action: :for_project, args: [:project_id])
      define(:list_threads_for_projects, action: :for_projects, args: [:project_ids])
      define(:rename_thread, action: :rename, args: [:title])
      define(:delete_thread, action: :soft_delete)
    end

    resource Axonn.Engine.Run do
      define(:admit_run, action: :admit)

      define(:request_run,
        action: :request,
        args: [:thread_id, :instruction, {:optional, :pipeline}]
      )

      define(:admit_house_run, action: :admit_house)
      define(:admit_flow_run, action: :admit_flow)
      define(:wait_run, action: :wait)
      define(:wake_run, action: :wake)
      define(:list_child_runs, action: :children, args: [:run_id])
      define(:get_run, action: :read, get_by: [:id])
      define(:list_runs, action: :read)
      define(:list_active_runs, action: :active)
      define(:list_runs_occupying_threads, action: :occupying_thread)
      define(:performance_figures, action: :performance, args: [:from, :to, :split])

      define(:list_runs_for_thread, action: :for_thread, args: [:thread_id])
      define(:latest_run_for_thread, action: :latest_for_thread, args: [:thread_id])
      define(:latest_runs_for_threads, action: :latest_for_threads, args: [:thread_ids])
      define(:list_live_runs, action: :live)
      define(:list_abandoned_runs, action: :abandoned)

      define(:list_runs_with_expired_capture,
        action: :with_expired_capture,
        args: [:captured_before]
      )

      define(:list_compactable_runs, action: :compactable, args: [:idle_since])
      define(:note_events_archived, action: :note_events_archived)

      define(:list_waiting_runs, action: :waiting_for_tenant, args: [:tenant_id])
      define(:list_slot_holders, action: :slot_holders, args: [:tenant_id])
      define(:start_run, action: :start)
      define(:park_run, action: :park)
      define(:resume_run, action: :resume)
      define(:complete_run, action: :complete)
      define(:fail_run, action: :fail, args: [:terminal_cause])
      define(:cancel_run, action: :cancel, args: [:terminal_cause])
      define(:reroute_run, action: :reroute)
      define(:expire_run, action: :expire)
      define(:strand_run, action: :strand)
      define(:settle_lapsed_stage, action: :settle_lapsed_stage)
      define(:reserve_spend, action: :reserve_spend, args: [:stage_id, :amount_usd])

      define(:settle_spend,
        action: :settle_spend,
        args: [:stage_id, :reserved_usd, :actual_usd]
      )

      define(:correct_spend, action: :correct_spend, args: [:spent_usd])
      define(:raise_budget, action: :raise_budget, args: [:amount_usd, :lifted_by])
      define(:hold_stage_lease, action: :hold_stage_lease, args: [:holder, :expires_at])
      define(:advance_run, action: :advance, args: [:current_stage])
      define(:attach_sandbox, action: :attach_sandbox, args: [:sandbox_ref, :provisioned_by_run?])
      define(:release_run, action: :release)
      define(:record_run_artifact, action: :record_artifact, args: [:type, :content])
      define(:record_run_attachment, action: :record_attachment, args: [:key, :value])
      define(:settle_brief, action: :settle_brief, args: [:brief])
      define(:hold_design_request, action: :hold_design_request, args: [:design_request])
      define(:list_runs_lacking_fact_artifacts, action: :lacking_fact_artifacts)
      define(:list_runs_holding_environment_columns, action: :holding_environment_columns)
      define(:work_against_plan, action: :work_against_plan, args: [:project_plan_id])
      define(:record_run_start, action: :record_start, args: [:commit_sha, :migrations_before])
      define(:settle_items, action: :settle_items, args: [:items])
      define(:record_run_restore, action: :record_restore, args: [:restore])
      define(:record_run_escalation, action: :record_escalation, args: [:route_facts])
    end

    resource Axonn.Engine.ProjectPlan do
      define(:revise_plan, action: :revise)
      define(:latest_plan, action: :latest, args: [:project_id], not_found_error?: false)
      define(:plan_history, action: :history, args: [:project_id])
      define(:get_plan, action: :read, get_by: [:id])
    end

    resource Axonn.Engine.Profiles.Layer do
      define(:publish_profile_layer, action: :publish)
      define(:current_profile_layers, action: :current)

      define(:profile_layer_history, action: :history, args: [:subject])
    end

    resource Axonn.Engine.Evals.Experiment do
      define(:define_experiment, action: :define)
      define(:start_experiment, action: :start)
      define(:pause_experiment, action: :pause)
      define(:resume_experiment, action: :resume)
      define(:stop_experiment, action: :stop)
      define(:conclude_experiment, action: :conclude)
      define(:list_experiments, action: :read)
      define(:get_experiment, action: :read, get_by: [:id])

      define(:running_experiment_for_route,
        action: :running_for_route,
        args: [:route],
        not_found_error?: false
      )
    end

    resource Axonn.Engine.Evals.ExperimentArm do
      define(:add_experiment_arm, action: :add)
      define(:experiment_arms, action: :for_experiment, args: [:experiment_id])
      define(:list_experiment_arms, action: :read)
    end

    resource Axonn.Engine.Evals.ExperimentAssignment do
      define(:assign_experiment_arm, action: :assign)

      define(:experiment_assignment,
        action: :for_project,
        args: [:experiment_id, :project_id],
        not_found_error?: false
      )
    end

    resource Axonn.Engine.Evals.GoldenSet do
      define(:publish_golden_set, action: :publish)
      define(:current_golden_sets, action: :current)
      define(:golden_set_history, action: :history, args: [:name])
    end

    resource Axonn.Engine.Evals.Replay do
      define(:prepare_replay, action: :prepare)
      define(:start_replay, action: :start)
      define(:finish_replay, action: :finish)
      define(:get_replay, action: :read, get_by: [:id])
      define(:list_replays, action: :read)
    end

    resource Axonn.Engine.Evals.ReplayPair do
      define(:open_replay_pair, action: :open)
      define(:prefer_replay_pair, action: :prefer)
      define(:replay_pairs, action: :for_replay, args: [:replay_id])
    end

    resource Axonn.Engine.Prompt.Version do
      define(:publish_prompt_version, action: :publish)
      define(:current_prompt_versions, action: :current)
      define(:prompt_version_history, action: :history, args: [:subject])
      define(:prompt_version, action: :by_version, args: [:subject, :version])
    end

    resource Axonn.Engine.TenantAdmission do
      define(:open_tenant_admission, action: :open)
      define(:get_tenant_admission, action: :for_tenant, args: [:tenant_id], get?: true)
      define(:list_tenant_admissions, action: :read)
      define(:reserve_run_slot, action: :reserve, args: [:thread_id])
      define(:release_run_slot, action: :release_slot)
      define(:occupy_run_slot, action: :occupy)
      define(:set_concurrent_run_cap, action: :set_cap)
      define(:reconcile_run_slots, action: :reconcile, args: [:active_runs])
    end

    resource Axonn.Engine.RunEvent do
      define(:emit_run_event, action: :emit)
      define(:get_run_event, action: :read, get_by: [:id])
      define(:list_run_events, action: :read)
      define(:list_events_for_run, action: :for_run, args: [:run_id])
      define(:list_events_for_run_after, action: :for_run_after, args: [:run_id, :after_seq])

      define(:latest_event_for_run_of_kind,
        action: :latest_for_run_of_kind,
        args: [:run_id, :kind],
        get?: true
      )

      define(:latest_event_for_stage_of_kind,
        action: :latest_for_stage_of_kind,
        args: [:run_id, :stage_id, :kind],
        get?: true
      )

      define(:compact_run_event, action: :compact)
      define(:tool_result, action: :tool_result, args: [:event_id])
    end

    # The person's sentence addressed to a role of a run in
    # flight; `Axonn.Engine.Directives` is where the exactly-once delivery
    # lives, and these are the writes it composes.
    resource Axonn.Engine.RunDirective do
      define(:address_run_directive, action: :address)
      define(:get_run_directive, action: :read, get_by: [:id])
      define(:list_run_directives, action: :read)
      define(:list_pending_directives, action: :pending, args: [:run_id])
      define(:list_directives_for_run, action: :for_run, args: [:run_id])
      define(:list_directives_for_thread, action: :for_thread, args: [:thread_id])
      define(:mark_directive_delivered, action: :mark_delivered)
      define(:mark_directive_undelivered, action: :mark_undelivered)
      define(:withdraw_directive, action: :withdraw)
    end

    # Every sentence a person sends, once, with the fate its
    # destination settled it to.
    resource Axonn.Engine.ReplySuggestion do
      define(:offer_reply_suggestion, action: :offer)
      define(:latest_reply_suggestion, action: :latest, args: [:run_id], not_found_error?: false)
      define(:list_reply_suggestions_for_run, action: :for_run, args: [:run_id])
    end

    resource Axonn.Engine.Message do
      define(:send_message, action: :send)
      define(:get_message, action: :read, get_by: [:id])
      define(:settle_message, action: :settle, args: [:fate])
      define(:interpret_message, action: :interpret, args: [:interpretation])
      define(:list_messages_for_thread, action: :for_thread, args: [:thread_id])
      define(:list_held_messages, action: :held, args: [:thread_id])

      define(:list_messages_for_addressee,
        action: :for_addressee,
        args: [:addressee_kind, :addressee_ref]
      )
    end

    resource Axonn.Engine.Gate do
      define(:open_gate, action: :open)
      define(:get_gate, action: :read, get_by: [:id])
      define(:list_gates, action: :read)
      define(:list_gates_for_run, action: :for_run, args: [:run_id])
      define(:open_gate_for_run, action: :open_for_run, args: [:run_id], get?: true)
      define(:list_expired_open_gates, action: :expired_and_open)
      define(:decide_gate, action: :decide, args: [:decision])
      define(:amend_gate_decision, action: :amend, args: [:decision])
      define(:answer_gate, action: :answer, args: [:decision])
      define(:reject_gate, action: :reject, args: [:disposition])
      define(:expire_gate, action: :expire)
      define(:cancel_gate, action: :cancel)
    end

    resource Axonn.Engine.Stage do
      define(:begin_stage, action: :begin)
      define(:get_stage, action: :read, get_by: [:id])
      define(:list_stages, action: :read)
      define(:list_stages_for_run, action: :for_run, args: [:run_id])
      define(:list_stages_lacking_invocations, action: :lacking_invocations)
      define(:record_step, action: :record_step)
      define(:settle_step, action: :settle_step)
      define(:mark_stale, action: :mark_stale)
      define(:record_job, action: :record_job, args: [:job_ref])
      define(:role_performance, action: :role_performance, args: [:from, :to, :split])
      define(:stage_performance, action: :stage_performance, args: [:from, :to, :split])
      define(:continue_stage, action: :continue)
      define(:record_estimate, action: :record_estimate, args: [:amount_usd, :basis])
      define(:hold_reservation, action: :hold_reservation, args: [:amount_usd])
      define(:release_reservation, action: :release_reservation, args: [:amount_usd])

      define(:record_harness_session,
        action: :record_harness_session,
        args: [:harness_session_id]
      )

      define(:record_sent_sections,
        action: :record_sent_sections,
        args: [:sent_sections]
      )

      define(:record_manifest, action: :record_manifest, args: [:manifest, :manifest_digest])
      define(:record_stage_account, action: :record_account)
      define(:record_account, action: :record_account, args: [:report])
      define(:record_plan, action: :record_plan, args: [:plan])
      define(:record_self_check, action: :record_self_check, args: [:self_check])
      define(:record_stage_size, action: :record_size, args: [:size])
      define(:finish_stage, action: :finish, args: [:outcome])
      define(:finish_reused_stage, action: :finish_reused, args: [:reused_from_stage_id])
    end

    resource Axonn.Engine.StageToolCount do
      define(:record_stage_tool_count, action: :record)
    end

    resource Axonn.Engine.Invocation do
      define(:record_invocation, action: :record)
      define(:executor_calls, action: :for_run, args: [:run_id])
      define(:unrecorded_calls, action: :unrecorded_for_run, args: [:run_id])
    end

    resource Axonn.Engine.RunCursor do
      define(:get_run_cursor, action: :read, get_by: [:run_id], not_found_error?: false)
    end

    resource Axonn.Engine.RunWall do
      define(:record_wall, action: :record)
      define(:count_wall_again, action: :count_again)
      define(:list_walls_for_run, action: :for_run, args: [:run_id])
      define(:list_walls, action: :read)
      define(:wall_performance, action: :wall_performance, args: [:from, :to])
    end

    resource Axonn.Engine.Artifact do
      define(:record_artifact, action: :record)
      define(:get_artifact, action: :read, get_by: [:id])
      define(:list_run_artifacts, action: :for_run, args: [:run_id])
      define(:list_stage_artifacts, action: :for_stage, args: [:stage_id])
      define(:latest_artifact, action: :latest, args: [:run_id, :type])
      define(:artifacts_for_key, action: :for_key, args: [:key])
      define(:forget_artifact, action: :forget)
    end

    resource Axonn.Engine.ClientError do
      define(:report_client_error, action: :report)
      define(:list_client_errors, action: :read)
    end
  end

  @doc """
  Forks `run_id`'s thread at that run (`agents/FR-443`). Takes `scope:` and
  an optional `title:`; a run the scope cannot read is `{:error, :not_found}`.
  """
  @spec fork_thread(String.t(), keyword()) ::
          {:ok, Axonn.Engine.Fork.forked()} | {:error, term()}
  def fork_thread(run_id, opts), do: Axonn.Engine.Fork.fork(run_id, opts)

  @doc """
  Sends the flow run `run_id` the signal `name` with `payload`
  (`agents/FR-465`): kept until a `wait on: {:signal, name}` takes it, and
  dropped for a run already over. `:ok` either way.
  """
  @spec signal(String.t(), atom(), map(), keyword()) :: :ok | {:error, term()}
  def signal(run_id, name, payload, opts),
    do: Axonn.Engine.Flow.Signals.send(run_id, name, payload, opts)

  @doc """
  The run figures of `split` in `[from, to)` (`agents/FR-292`); a `nil` bound
  is open. `pipeline:` names whose runs are counted (`agents/FR-396`, default
  `Axonn.Engine.Pipelines.default/0`); the split `:stage` groups them by the
  stages that pipeline runs. Other options are the action's.
  """
  @spec run_performance(DateTime.t() | nil, DateTime.t() | nil, atom() | nil, keyword()) ::
          {:ok, [map()]} | {:error, term()}
  def run_performance(from, to, split, opts \\ []) do
    {params, opts} = performance_params(opts)
    performance_figures(from, to, split, params, opts)
  end

  @doc "See `run_performance/4`; raises on an error."
  @spec run_performance!(DateTime.t() | nil, DateTime.t() | nil, atom() | nil, keyword()) ::
          [map()]
  def run_performance!(from, to, split, opts \\ []) do
    {params, opts} = performance_params(opts)
    performance_figures!(from, to, split, params, opts)
  end

  @doc """
  What a run holds as product facts, read from its newest `settled_brief`,
  `shape`, `design_request` and `product_plan` artifacts (`agents/FR-435`);
  a fact with no artifact reads `nil`, and `clients` and `items` read empty.
  `briefed_at` is when the brief settled.
  """
  @renders %{"plain" => :plain, "live" => :live}
  @clients %{"web" => :web, "mobile" => :mobile, "desktop" => :desktop}

  @spec run_facts(Axonn.Engine.Run.t(), keyword()) :: map()
  def run_facts(run, opts \\ []) do
    settled_brief = Axonn.Engine.Artifacts.latest(run, :settled_brief, opts)
    settled = content_of(settled_brief)

    %{
      brief: settled["brief"],
      briefed_at: settled_brief && settled_brief.inserted_at,
      render: Map.get(@renders, settled["render"]),
      clients: Enum.map(settled["clients"] || [], &Map.get(@clients, &1, &1)),
      items: settled["items"] || [],
      shape: content(run, :shape, opts) |> nil_if_empty(),
      design_request: run_design_request(run, opts),
      project_plan_id: run_plan_id(run, opts)
    }
  end

  @doc "The plan revision a run works against, from its `product_plan` artifact (`agents/FR-435`)."
  @spec run_plan_id(Axonn.Engine.Run.t(), keyword()) :: Ecto.UUID.t() | nil
  def run_plan_id(run, opts \\ [authorize?: false]),
    do: run |> Axonn.Engine.Artifacts.latest(:product_plan, opts) |> ref_of()

  @doc "The design request a run holds, from its `design_request` artifact (`agents/FR-435`)."
  @spec run_design_request(Axonn.Engine.Run.t(), keyword()) :: map() | nil
  def run_design_request(run, opts \\ [authorize?: false]),
    do: run |> content(:design_request, opts) |> nil_if_empty()

  @doc "A stage's `output`, `plan`, `self_check_detail` or `size`, from its artifacts (`agents/FR-436`)."
  @spec stage_product(Axonn.Engine.Stage.t(), Axonn.Engine.StageProducts.field()) :: map() | nil
  defdelegate stage_product(stage, field), to: Axonn.Engine.StageProducts, as: :get

  @doc "The stages with their products read in one query (`agents/FR-436`)."
  @spec load_stage_products([Axonn.Engine.Stage.t()]) :: [Axonn.Engine.Stage.t()]
  defdelegate load_stage_products(stages), to: Axonn.Engine.StageProducts, as: :load

  @doc "Each stage's `field` product by stage id, read for that field only (`agents/FR-436`)."
  @spec stage_products_of([Ecto.UUID.t()], Axonn.Engine.StageProducts.field()) :: %{
          Ecto.UUID.t() => map()
        }
  defdelegate stage_products_of(ids, field), to: Axonn.Engine.StageProducts, as: :of

  @doc "The environment a run works in, from its hosting attachment (`agents/FR-435`)."
  @spec run_environment_id(Axonn.Engine.Run.t()) :: Ecto.UUID.t() | nil
  defdelegate run_environment_id(run), to: Axonn.Engine.RunWorkspace, as: :environment_id

  @doc "The engine clock's now: a test's bound fake clock, else the system's (`testing/FR-041`)."
  @spec now() :: DateTime.t()
  defdelegate now(), to: Axonn.Engine.Clock

  defp content(run, type, opts),
    do: run |> Axonn.Engine.Artifacts.latest(type, opts) |> content_of()

  defp content_of(%{content: content}) when is_map(content), do: content
  defp content_of(_none), do: %{}

  defp ref_of(%{ref: ref}) when is_binary(ref), do: ref
  defp ref_of(_none), do: nil

  defp nil_if_empty(content) when content == %{}, do: nil
  defp nil_if_empty(content), do: content

  defp performance_params(opts) do
    {params, opts} = Keyword.split(opts, [:pipeline, :include_replays])
    {Map.new(params), opts}
  end
end
