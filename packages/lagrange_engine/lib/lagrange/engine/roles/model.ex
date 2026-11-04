defmodule Lagrange.Engine.Roles.Model do
  @moduledoc """
  The one place a role talks to a model: a role with its own port to the CLI
  would be a second model path, and would lose the metering.

  Tests stub `Lagrange.ModelAccess.Cli.Driver`, but `Lagrange.ModelAccess.Consumption.record_delegated/3`
  and `Events.extract_usage/1` still run for real on the stub's event stream.

  Every call carries the tenant, the run and an `interaction_ref` of
  `"<stage_id>:<phase>"` (`delegated_attribution/2`).

  ⚠️ the consumption record's `:record` is a content-preserving upsert, so a key per
  run alone would drop every call after the first.

  A harness that reports no `apiKeySource` is still called, and its
  consumption becomes an `AccountingGap`.

  ## One backend, no fallback

  ⚠️ A backend is admissible only if it meters usage from the provider's own
  accounting or declares the call unmeterable. The harness self-reports, and
  the ledger says so: `measurement: :self_reported`.

  With no driver configured a call answers
  `{:error, {:backend_not_wired, :delegated_cli}}`, and
  `Lagrange.Engine.Roles.Model.Guard` refuses that configuration at boot.

  ## Transcript, bounds and effort

  `Lagrange.Engine.Roles.Model.Transcript` shares the driver's one `:on_event`;
  it is not a metering path.

  ⚠️ Prose is per call: `phase` rides on every prose payload, merged on
  `{run_id, stage_id, phase}`.

  No stage bound is derived here: the silence deadline is the driver's and
  the wall clock is `Lagrange.Engine.Workers.StageWorker`'s.
  What a call launches with is its subject's resolved profile
  (`agents/FR-275`, `model-access/FR-027`): `Lagrange.Engine.Profiles.Loader`
  reads the registry once per call, `Lagrange.Engine.Profiles.resolve/2` picks
  the model, fallback, effort rung, turns and tools, and the stage's grant is
  narrowed to the profile's platform tools. With no layers that is the
  shipped configuration (`efforts:` one rung per attempt, the last
  repeating); with an unreadable registry it is the same, and the manifest
  says so.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Budget
  alias Lagrange.Engine.RunWorkspace
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Executor.Codec
  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Executor.Request
  alias Lagrange.Engine.Executors
  alias Lagrange.Engine.Manifest
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Roles.Model.HarnessAccount
  alias Lagrange.Engine.Roles.Model.Transcript
  alias Lagrange.Engine.Roles.PromptSections
  alias Lagrange.Engine.Roles.Role
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Runtime
  alias Lagrange.Engine.StageTools
  alias Lagrange.Engine.Runtime.Watcher
  alias Lagrange.Engine.Grants
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Workspace

  require Logger

  @doc """
  Runs one model interaction on behalf of `context`, attributed to `phase`.

  `phase` names the step within the stage (`:plan`, `:execute`) and is what
  separates one call's consumption from the next's.

  ## Options

    * `:reply` -- what this call's reply *is*: `:prose` (the default) when it is
      addressed to the person, `:structured` when the prompt demands a
      serialization or a produced document. A `:structured` call records no
      prose, so the envelope never reaches the transcript.

  ⚠️ The default is `:prose`: forgetting to declare makes a run say too much,
  which is visible, rather than go silent, which nobody can notice.

    * `:json_schema` -- launches with `--json-schema` (`agents/FR-281`), and
      the call answers `{:ok, %{text: text, structured_output: map | nil}}`.

  ## A run that is not running makes no call

  The run's stored state is read right before the launch, never the copy the
  context holds. Unless it is in `Lagrange.Engine.Run.executing_states/0`,
  nothing is launched and the call answers `{:stopped, state}`, which is a
  stop and never a failure of the role. A call the run's stop reached while
  it ran answers the same, whatever the turn returned.
  """
  @spec complete(Context.t(), atom(), String.t() | [map()], keyword()) ::
          {:ok, String.t()}
          | {:ok, %{text: String.t(), structured_output: map() | nil}}
          | {:refused, Role.refusal()}
          | {:stopped, atom()}
          | {:error, term()}
  def complete(%Context{} = context, phase, prompt, opts \\ []) when is_atom(phase) do
    dispatch(context, phase, prompt, opts)
  end

  @reply_contracts [:prose, :structured]

  # ⚠️ Validated here: a typo'd contract must not reach `Prose.carried_blocks/1`
  # silently. The fallback stays `:prose`, so an unclassified call keeps speaking.
  defp reply_contract(declared) do
    case declared do
      contract when contract in @reply_contracts ->
        contract

      other ->
        Logger.error(
          "agents: #{inspect(other)} is not a reply contract " <>
            "(#{inspect(@reply_contracts)}); using :prose"
        )

        :prose
    end
  end

  defp dispatch(context, :execute, prompt, opts) do
    result = launch_call(context, :execute, prompt, opts)

    if (continues_plan?(context) or sent_back_from(context) != nil) and resume_refused?(result),
      do: launch_call(fresh(context), :execute, prompt, opts),
      else: result
  end

  defp dispatch(context, phase, prompt, opts), do: launch_call(context, phase, prompt, opts)

  defp launch_call(context, phase, prompt, opts) do
    case Harness.driver() do
      nil ->
        {:error, {:backend_not_wired, :delegated_cli}}

      driver ->
        # `model-access/FR-064`: a call with no binding in the residency
        # fails here, before anything is granted, reserved or launched.
        case resolve(context, phase) do
          %{refusal: nil} = resolved ->
            launch_resolved(context, phase, prompt, opts, driver, resolved)

          %{refusal: refusal} ->
            {:error, refusal}
        end
    end
  end

  defp launch_resolved(context, phase, prompt, opts, driver, resolved) do
    attribution = delegated_attribution(context, phase)

    # ⚠️ Popped, not read: an unknown key in the driver's opts may reach the
    # CLI argv.
    {declared, opts} = Keyword.pop(opts, :reply, :prose)
    reply = reply_contract(declared)
    :ok = Grants.allow(context.tools, resolved.platform_tools, context.profiles)

    # Set here, overriding any caller value: keeping the raw stream is the
    # run's decision, and the driver cannot read the run row.
    opts =
      opts
      |> Keyword.put(:capture_raw_stream?, capture_raw_stream?(context))
      |> Keyword.put(:raw_sink, Lagrange.Engine.Roles.Model.Delegated.RawStream)
      # `agents/FR-264`: each invocation's record is named by its stage and call.
      |> Keyword.put(:raw_record, %{
        stage_id: context.stage.id,
        call: to_string(phase),
        role: context.stage.role
      })
      |> Keyword.put(:system, system_layers(context))
      |> Harness.put_stage(
        resume_session_id: resumable_session(context),
        session_id: preset_session(context, phase),
        tool_grant: context.tools
      )
      |> with_profile(resolved)
      |> web_fetch(context, resolved)
      |> Lagrange.Engine.Attachments.put(
        context.run,
        PromptSections.sent_message_ids(context, phase)
      )

    # ⚠️ A resumed session already holds the brief and the plan; re-sending
    # the execute prompt would make a half-done coder start over.
    {prompt, sent} = PromptSections.build(prompt, context, phase)

    # ⚠️ The watcher subscribes to the run's stop first, and the run's
    # state is read after it: a stop committed before
    # the read is seen by it, and one committed after reaches the watcher.
    {:ok, watcher} = Watcher.watch(context.run.id)

    try do
      case Context.halted(context) do
        :live ->
          case open_call(context, resolved) do
            :parked ->
              {:stopped, :awaiting_input}

            :held ->
              {:refused, :invocation_in_flight}

            {:ok, reserved} ->
              opts = reserving(opts, reserved)

              launch = %{
                call: phase,
                opts: opts,
                effort_rung: resolved.rung,
                resolved: resolved,
                reserved_usd: reserved
              }

              invoke(
                context,
                driver,
                {phase, launch},
                {prompt, sent},
                opts,
                attribution,
                reply
              )
          end

        {:halted, {:run_not_executable, _id, state}} ->
          {:stopped, state}
      end
    else
      result -> after_watch(result, Watcher.unwatch(watcher), context)
    catch
      kind, reason ->
        Watcher.unwatch(watcher)
        :erlang.raise(kind, reason, __STACKTRACE__)
    end
  end

  # A replayed call spends nothing, so it reserves nothing (`agents/FR-421/S4`).
  defp open_call(%Context{run: %{executor_mode: :replay}}, _resolved), do: {:ok, nil}
  defp open_call(context, resolved), do: Budget.open_call(context, resolved)

  # The reservation is the call's ceiling, over any profile value.
  defp reserving(opts, nil), do: opts

  defp reserving(opts, %Decimal{} = reserved),
    do: Keyword.put(opts, :max_budget_usd, Decimal.to_float(reserved))

  # ⚠️ A turn the stop reached is a stop, whatever it returned: a resume may
  # have the run `:running` again, and carrying the stopped stage on would
  # put two turns on one stage.
  defp after_watch({:stopped, _state} = stopped, _watch, _context), do: stopped
  defp after_watch(result, :ok, _context), do: result

  defp after_watch(_result, :stopped, context) do
    case Context.halted(context) do
      {:halted, {:run_not_executable, _id, state}} -> {:stopped, state}
      :live -> {:stopped, context.run.state}
    end
  end

  # ⚠️ `:on_event` is claimed, not offered: the run's prose and tool calls are
  # what the platform shows.
  #
  # Registered in this process and released in `after`, so the invocation in
  # flight can be found by its run (`Lagrange.Engine.Runtime.invocation/1`).
  #
  # The call is a span; `Lagrange.ModelAccess.Consumption.record_delegated/3` names its ledger
  # row from inside it.
  defp invoke(context, driver, {phase, launch}, {prompt, sent}, opts, attribution, reply) do
    Lagrange.Tracing.with_span(
      "lagrange.model.delegated_cli",
      %{"lagrange.phase" => to_string(phase)},
      fn ->
        :ok = Runtime.register_invocation(context.run.id)
        request = request(context, phase, prompt, launch)
        started_at = Lagrange.Engine.Clock.now()

        streamed = fn answer ->
          Transcript.streaming(context, phase, transcript(reply, opts), fn on_event ->
            answer.(
              stamping(context.run.id, noting_session(context, {phase, sent, launch}, on_event))
            )
          end)
        end

        {result, call} =
          try do
            Executor.dispatch(
              request,
              fn ->
                streamed.(fn on_event ->
                  # Launched and metered in one place:
                  # a path that cannot be resolved, or a reason the driver
                  # classifies as pre-launch, is a refusal and records nothing.
                  Harness.invoke_metered(
                    driver,
                    prompt,
                    fn -> launch_paths(attribution) end,
                    Keyword.put(opts, :on_event, on_event),
                    attribution
                  )
                end)
              end,
              Codec.Stream,
              replay: fn lines -> streamed.(&Recording.play(lines, &1)) end
            )
          after
            Runtime.unregister_invocation(context.run.id)
          end

        # Metered already by `Lagrange.Engine.Harness.invoke_metered/5`.
        # ⚠️ The account is recorded on every branch, `nil` included, so a
        # run's ending carries the call that ended it.
        _ = record_harness_account(result)
        # The stage's own account, per invocation (`agents/FR-290`).
        _ =
          Lagrange.Engine.Account.record(context, result,
            operation: phase,
            request_key: call.request_key,
            recording_id: call.recording_id,
            origin: call.origin,
            started_at: started_at,
            reserved_usd: launch[:reserved_usd]
          )

        case result do
          # A call the harness stopped at its ceiling parks the run with its
          # session kept (`agents/FR-425/S2`); it is not the role's failure.
          {:ok, %{text: _text, events: events}} ->
            if at_ceiling?(events),
              do: stop_at_ceiling(context),
              else: replied(result, attribution, opts)

          # ⚠️ The reason is UNWRAPPED on the way out. A role that pattern
          # matches `{:error, {:unresponsive, _}}` must keep matching.
          {:interrupted, reason, _events} ->
            {:error, reason}

          # ⚠️ The one refusal: this run's home is held by an invocation that
          # is succeeding. `:cannot_confine` and `:storage_unavailable` stay
          # errors, since waiting changes nothing for them.
          {tag, {:agent_home_busy, _path}} when tag in [:refused, :error] ->
            {:refused, :invocation_in_flight}

          {tag, reason} when tag in [:refused, :error] ->
            {:error, reason}
        end
      end
    )
  end

  defp replied({:ok, %{text: text, events: events}}, attribution, opts) do
    with {:ok, text} <- refuse_if_denied(text, events, attribution) do
      {:ok, reply(text, events, opts)}
    end
  end

  defp at_ceiling?(events) when is_list(events),
    do: Enum.any?(events, &match?(%{"type" => "result", "subtype" => "error_max_budget_usd"}, &1))

  defp at_ceiling?(_events), do: false

  defp stop_at_ceiling(context) do
    :parked = Budget.park(context, :run_budget)
    {:stopped, :awaiting_input}
  end

  defp request(context, phase, prompt, launch) do
    %Request{
      executor_id: Executors.Model.executor_id(),
      version: Executors.Model.version(),
      operation: phase,
      inputs: [
        prompt: Lagrange.Engine.Executor.Recording.Fixtures.prompt(prompt),
        effort_rung: launch.effort_rung
      ],
      run_scoped: [],
      run_values: run_values(context, launch),
      stage_id: context.stage && context.stage.id,
      run_id: context.run.id,
      tenant_id: context.run.tenant_id,
      mode: Map.get(context.run, :executor_mode) || :live,
      input_key: Executor.input_key(context),
      workspace: workspace(context.run),
      flow: Map.get(context.run, :pipeline),
      step: context.stage && context.stage.role
    }
  end

  defp run_values(%Context{run: run}, launch) do
    %{
      project_id: Map.get(run, :project_id),
      thread_id: Map.get(run, :thread_id),
      environment_id: RunWorkspace.environment_id(run),
      workspace: workspace(run),
      session_id: Keyword.get(launch.opts, :session_id)
    }
  end

  defp workspace(%Lagrange.Engine.Run{} = run), do: Lagrange.Engine.RunWorkspace.path(run)
  defp workspace(_run), do: nil

  # The stage's own session, named on the building launch:
  # `Lagrange.Engine.Stage`'s `:begin` mints `model_session_id` and it becomes
  # `--session-id` here. A caller's `:session_id` wins; `Lagrange.Engine.Harness.put_stage/2`
  # names no new session when one is resumed.
  #
  # ⚠️ `:execute` only: a preset id is claimable once, and the building call is
  # the one a continuation resumes.
  #
  # Claimed once (`agents/FR-379`): a launch after the harness announced the
  # stage's id is a re-ask, and the same `--session-id` is refused as in use,
  # so it names a session of its own.
  defp preset_session(%Context{stage: %{id: stage_id, model_session_id: id}}, :execute)
       when is_binary(id) do
    if claimed?(stage_id, id), do: Ash.UUID.generate(), else: id
  end

  defp preset_session(_context, _phase), do: nil

  defp claimed?(stage_id, id) when is_binary(stage_id) do
    case Ash.get(Stage, stage_id, authorize?: false) do
      {:ok, %{harness_session_id: ^id}} -> true
      _unannounced -> false
    end
  end

  defp claimed?(_stage_id, _id), do: false

  # The conversation this stage would pick up, or `nil`: the session the harness
  # announced, `harness_session_id`, never the minted id.
  #
  # ⚠️ Offered on every phase: a planning call named no
  # session, so resuming the minted id exits 1 and records `execution_failed`.
  #
  # ⚠️ One function, read by the launch and by `PromptSections.build/3`, so the
  # two cannot disagree.
  #
  # ⚠️ The stage's own role only (`agents/FR-288`): a session another role's
  # stage announced is never resumed, so no role inherits another's context.
  @doc false
  def resumable_session(%Context{stage: %{role: role}, role_module: module} = context)
      when is_atom(module) and not is_nil(module) and not is_nil(role) do
    if module.role() == role, do: own_session(context)
  end

  def resumable_session(%Context{} = context), do: own_session(context)
  def resumable_session(_context), do: nil

  defp own_session(%Context{
         stage: %{harness_session_id: id, continuations: continuations}
       })
       when is_binary(id) and is_integer(continuations) and continuations > 0,
       do: id

  # A stage resumed after its node stopped picks up the
  # conversation its last invocation announced, as a continuation does.
  defp own_session(%Context{resumed?: true, stage: %{harness_session_id: id}})
       when is_binary(id),
       do: id

  defp own_session(%Context{} = context) do
    cond do
      continues_plan?(context) -> context.stage.harness_session_id
      stage = sent_back_from(context) -> stage.harness_session_id
      true -> nil
    end
  end

  @doc false
  @spec sent_back_from(Context.t()) :: Stage.t() | nil
  def sent_back_from(
        %Context{
          fresh?: false,
          resumed?: false,
          run: %{id: run_id} = run,
          stage: %{id: id, role: role, harness_session_id: nil, continuations: continuations}
        } = context
      )
      when is_binary(run_id) and continuations in [0, nil] do
    if Pipelines.capability(run, role, :resumes_role_session) == true and
         not continues_plan?(context) do
      query =
        Lagrange.Engine.Stage
        |> Ash.Query.filter(
          id != ^id and role == ^role and not is_nil(finished_at) and
            not is_nil(harness_session_id)
        )
        |> Ash.Query.sort(finished_at: :desc)
        |> Ash.Query.limit(1)

      run_id
      |> Engine.list_stages_for_run!(authorize?: false, query: query)
      |> List.first()
    end
  end

  def sent_back_from(_context), do: nil

  @doc """
  Whether this launch is the execute call of a role declaring
  `continues_plan`, continuing the session its plan call announced
  (`agents/FR-323`).
  """
  @spec continues_plan?(Context.t()) :: boolean()
  def continues_plan?(%Context{
        resumed?: false,
        run: run,
        stage: %{role: role, harness_session_id: id, continuations: continuations} = stage
      })
      when is_binary(id) and continuations in [0, nil],
      do:
        Pipelines.capability(run, role, :continues_plan) == true and
          is_map(Lagrange.Engine.StageProducts.get(stage, :plan))

  def continues_plan?(_context), do: false

  defp resume_refused?({:error, reason}), do: inspect(reason) =~ "No conversation found"
  defp resume_refused?(_result), do: false

  defp fresh(%Context{stage: stage} = context),
    do: %{context | fresh?: true, stage: %{stage | harness_session_id: nil}}

  # Off for a context with no run: the raw stream is a per-run decision.
  defp capture_raw_stream?(%Context{run: %{capture_raw_stream?: capture?}})
       when is_boolean(capture?),
       do: capture?

  defp capture_raw_stream?(_context), do: false

  @doc """
  The attribution the delegated backend carries.

  A plain map on telemetry the platform owns. `funding_source` is absent: only
  the harness knows who pays, and it is read from the `system`/`init` line
  afterwards.
  """
  @spec delegated_attribution(Context.t(), atom()) :: map()
  def delegated_attribution(%Context{} = context, phase) do
    %{
      tenant_ref: context.run.tenant_id,
      run_ref: context.run.id,
      # ⚠️ Passed as `nil`, not omitted, so the driver can refuse a run with no
      # environment by name rather than as a forgotten field.
      environment_ref: RunWorkspace.environment_id(context.run),
      interaction_ref: interaction_ref(context, phase),
      # `metering/FR-026`: the stage and call as fields of their own.
      stage_ref: context.stage.id,
      call: to_string(phase)
    }
  end

  # ⚠️ A harness that refused its tools still ends `subtype: "success"`, so the
  # denials are read on every invocation and any denial fails the run by name.
  #
  # `Lagrange.ModelAccess.Cli.Args.permission_mode/1` prevents the denials; this
  # check runs after the metering, since the refused turn still spent capacity.
  defp refuse_if_denied(text, events, attribution) do
    case Wire.permission_denials(events) do
      [] ->
        {:ok, text}

      [_ | _] = denials ->
        tools = denials |> Enum.map(&tool_name/1) |> Enum.uniq()

        Logger.error(
          "agents: invocation for run #{inspect(attribution[:run_ref])} was refused " <>
            "#{length(denials)} tool call(s) by the harness's own permission check " <>
            "(#{Enum.join(tools, ", ")}); the harness still reported success. " <>
            "Check `--permission-mode` in the launched argv."
        )

        # `agents/FR-291`: a refused tool is a wall on the stage. Never raises.
        Lagrange.Engine.Walls.record(%{
          run_id: attribution[:run_ref],
          stage_id: attribution[:stage_ref],
          code: :tool_refused,
          detail: %{"tools" => tools, "denials" => length(denials)}
        })

        {:error, {:permission_denied, tools}}
    end
  end

  defp transcript(reply, opts) do
    if Keyword.has_key?(opts, :json_schema),
      do: [reply: reply, withhold_tools: ["StructuredOutput"], summary: true],
      else: [reply: reply]
  end

  defp reply(text, events, opts) do
    if Keyword.has_key?(opts, :json_schema) do
      structured =
        case Wire.raw_result(events) do
          %{"structured_output" => output} when is_map(output) -> output
          _none -> nil
        end

      %{text: text, structured_output: structured}
    else
      text
    end
  end

  defp tool_name(%{"tool_name" => name}) when is_binary(name), do: name
  defp tool_name(_unnamed), do: "unknown"

  # What the harness said about how this invocation ended, kept for the
  # terminal transition this process may go on to perform.
  #
  # ⚠️ Evidence only: the classifier's first element is dropped, because the
  # cause comes from the driver's outcome.
  defp record_harness_account(result) do
    events =
      case result do
        {:ok, %{events: events}} when is_list(events) -> events
        {:interrupted, _reason, events} when is_list(events) -> events
        _no_events -> []
      end

    HarnessAccount.put(Wire.account(events))
  end

  # ⚠️ Every event stamps the run as alive before `on_event` runs, so a slow
  # transcript write cannot read as silence to
  # `Lagrange.Engine.Workers.StageWorker`.
  defp stamping(run_id, on_event) do
    fn event ->
      :ok = Runtime.note_output(run_id)
      on_event.(event)
    end
  end

  # Records the session the harness announced on its `init` line, while the
  # invocation is still open: the endings a continuation serves
  # never reach a terminal line. An execute launch's `init` also records the
  # digests of what its session was sent: from that line on,
  # the session holds the prompt.
  #
  # The same line records the stage's manifest for this call
  # (`agents/FR-290`): what the launch asked for beside what the child says it
  # is. `Lagrange.Engine.Manifest.record/2` never raises.
  #
  # ⚠️ It must not raise: `Lagrange.ModelAccess.Cli.Stream` reaps the child of a
  # raising callback, so every path ends by calling the wrapped callback.
  defp noting_session(
         %Context{stage: %Stage{} = stage} = context,
         {phase, sent, launch},
         on_event
       ) do
    fn event ->
      if Wire.init?(event) do
        _ = recording(stage, "its harness session", fn -> note_session(stage, context, event) end)

        _ =
          recording(stage, "what its session was sent", fn ->
            note_sent(stage, context, {phase, sent})
          end)

        _ = note_manifest(context, launch, event)
      end

      on_event.(event)
    end
  end

  defp noting_session(_context, _sent, on_event), do: on_event

  defp note_manifest(context, launch, event) do
    Manifest.record(context, Manifest.build(context, launch, event))
  rescue
    error ->
      Logger.warning(
        "agents: stage #{context.stage.id} could not build its manifest: " <>
          Exception.message(error)
      )
  end

  defp note_session(stage, context, event) do
    case Wire.session_id(event) do
      id when is_binary(id) and id != stage.harness_session_id ->
        Engine.record_harness_session(stage, id, scope: context.scope)

      _known_or_none ->
        {:ok, stage}
    end
  end

  defp note_sent(stage, context, {:execute, sent}),
    do: Engine.record_sent_sections(stage, sent, scope: context.scope)

  defp note_sent(stage, _context, _not_execute), do: {:ok, stage}

  defp recording(stage, what, write) do
    case write.() do
      {:ok, _stage} ->
        :ok

      {:error, reason} ->
        Logger.warning("agents: stage #{stage.id} could not record #{what}: " <> inspect(reason))
    end
  rescue
    error ->
      Logger.warning(
        "agents: stage #{stage.id} could not record #{what}: " <> Exception.message(error)
      )
  catch
    kind, reason ->
      Logger.warning(
        "agents: stage #{stage.id} could not record #{what}: " <>
          "#{inspect(kind)} #{inspect(reason)}"
      )
  end

  # Where one delegated invocation runs, decided here rather than by the driver.
  #
  # ⚠️ `:environment_missing` refuses a run that should have a workspace and has
  # none: in an empty directory the agent searches away its budget. A run with
  # no environment gets `{:ok, nil}` and passes.
  #
  # ⚠️ `Workspace.ensure_workspace_for/2`, not a bare path: it puts the
  # workspace under version control, so its writes can be committed.
  defp launch_paths(attribution) do
    with {:ok, storage_path} <- Workspace.run_path(attribution),
         {:ok, cwd} <-
           Workspace.ensure_workspace_for(attribution.tenant_ref, attribution.environment_ref) do
      {:ok, %{storage_path: storage_path, cwd: cwd}}
    end
  end

  @doc "The interaction reference for one stage phase. See the moduledoc."
  @spec interaction_ref(Context.t(), atom()) :: String.t()
  def interaction_ref(%Context{stage: stage}, phase), do: "#{stage.id}:#{phase}"

  # The call's subject resolved over the registry (`agents/FR-275`). The
  # stage's attempt picks the ladder's rung (`agents/FR-276`).
  defp resolve(%Context{run: run, stage: stage, profiles: profiles} = role, phase) do
    subject = Subjects.for_call(stage.role, Map.get(stage, :pass), phase)
    context = profiles || Loader.context(run, subject)
    Profiles.resolve(subject, %{context | attempt: attempt(stage), sends: sends(role, phase)})
  end

  defp sends(%Context{role_module: module}, phase) do
    if Code.ensure_loaded?(module) and function_exported?(module, :__sends__, 1),
      do: module.__sends__(phase),
      else: []
  end

  # `model-access/FR-030`: a pipeline role holds `WebFetch` by its resolved
  # profile, confined to the egress proxy, and goes without it when there
  # is no proxy.
  defp web_fetch(opts, %Context{} = context, resolved) do
    if Subjects.kind(resolved.subject) == :role do
      fetching(opts, context, StageTools.web_fetch?(resolved, StageTools.first_reader?(context)))
    else
      opts
    end
  end

  defp fetching(opts, context, true) do
    opts
    |> with_web_fetch()
    |> with_fetch_turns(StageTools.fetch_turns(context))
    |> Harness.confine_egress()
    |> case do
      {:ok, confined} ->
        confined

      :unavailable ->
        withheld(context)
        without_web_fetch(opts)
    end
  end

  defp fetching(opts, _context, false), do: without_web_fetch(opts)

  defp with_fetch_turns(opts, turns) do
    case Keyword.get(opts, :max_turns) do
      bound when is_integer(bound) -> Keyword.put(opts, :max_turns, max(bound, turns))
      _unbounded -> opts
    end
  end

  defp with_web_fetch(opts) do
    case Keyword.get(opts, :tools) do
      list when is_list(list) -> Keyword.put(opts, :tools, Enum.uniq(list ++ ["WebFetch"]))
      _default -> opts
    end
  end

  defp without_web_fetch(opts) do
    case Keyword.get(opts, :tools) do
      list when is_list(list) ->
        Keyword.put(opts, :tools, List.delete(list, "WebFetch"))

      "" ->
        opts

      _default ->
        Keyword.update(opts, :disallowed_tools, ["WebFetch"], &Enum.uniq(&1 ++ ["WebFetch"]))
    end
  end

  defp withheld(%Context{run: run, stage: stage}) do
    Engine.emit_run_event(
      %{
        run_id: run.id,
        stage_id: Map.get(stage, :id),
        kind: :tool_withheld,
        payload: %{"tool" => "WebFetch", "reason" => "egress_proxy_not_running"}
      },
      authorize?: false
    )
  rescue
    error ->
      Logger.warning("agents: could not record a withheld WebFetch: " <> Exception.message(error))
  end

  defp system_layers(%Context{stage: %{role: role}, prompt: prompt}),
    do: Lagrange.Engine.Prompt.system(role, prompt)

  defp attempt(stage) do
    case Map.get(stage, :attempt) do
      n when is_integer(n) and n >= 1 -> n
      _none -> 1
    end
  end

  # The resolved launch options (`model-access/FR-027`), under any the
  # caller set. A `nil` is put, not dropped: `Cli.Args` reads a present
  # `nil` as no flag, which is how a resolved "none" stays none.
  defp with_profile(opts, resolved) do
    resolved
    |> Profiles.launch_opts()
    |> Enum.reduce(opts, fn {key, value}, acc -> Keyword.put_new(acc, key, value) end)
  end
end
