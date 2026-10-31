defmodule Lagrange.ModelAccess.Cli.Stream do
  @moduledoc """
  One launched CLI child, from the pre-flight to its last byte: the
  availability and confinement checks, the port through the MuonTrap
  wrapper, the read loop with its acknowledgements and its no-output
  deadline, and the result or the `Lagrange.ModelAccess.Cli.Interruption`
  the child's end becomes.

  Called by `Lagrange.ModelAccess.Cli.invoke/3` once options are checked and the
  agent home is held. The raw-stream sink arrives in the options.

  ## The escalation

  A stop (`Lagrange.ModelAccess.Cli.interrupt/1`) and the no-output deadline end
  a child the same way: the harness's interrupt, then `interrupt_grace_ms` for
  its `result`; then the input closed and `exit_grace_ms` to exit; then the
  kill. Only a killed child with no terminal line leaves a metering gap.

  A caller's `{:halt, reason}` enters the same escalation: the invocation
  answers `{:halted, reason}` once the terminal line is read or the graces end
  (`model-access/FR-041`), and the callback is not called again.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Backend.Availability
  alias Lagrange.ModelAccess.Cli.Input
  alias Lagrange.ModelAccess.Cli.Interruption

  require Logger

  # What `Lagrange.ModelAccess.Cli.interrupt/1` sends the invoking process.
  @interrupt {Lagrange.ModelAccess.Cli, :interrupt}

  # Options this driver consumes itself, stripped before `invocation_args/2`
  # because MuonTrap raises on an unknown option.
  @driver_opts [
    :on_event,
    :deadline_ms,
    :env,
    :storage_path,
    :workspace_path,
    :egress,
    :cd,
    :capture_raw_stream?,
    :raw_sink,
    :raw_record,
    :references
  ]

  # Compile-time: `Mix` is not loaded in a release.
  @test_build? Mix.env() == :test

  # Bytes of the child's own output a failure detail carries: enough for a CLI
  # error message, bounded because the detail goes to a `jsonb` column and
  # every subscriber.
  @output_tail_bytes 512

  # First step of `launch/4`, before disk or port. Not hoisted above
  # `exclusively/2`, so a retry sees `:agent_home_busy` rather than
  # `:unauthenticated`. Not a `Backend.Refusal`: waiting will not help.
  defp refuse_unavailable(opts) do
    case Lagrange.ModelAccess.Backend.invocation_availability(opts) do
      %Availability{available?: true} -> :ok
      %Availability{} = availability -> {:error, {:unavailable, availability}}
    end
  end

  # The test tier gate lives at the spawn, not in tags, because `--only <tag>`
  # un-excludes `:integration_cli` modules. Only the real command is refused,
  # so shell-script doubles still exercise the launch. Raises, since a returned
  # refusal would read as a missing credential.
  defp refuse_untiered_test_launch! do
    if @test_build? and
         Lagrange.ModelAccess.Cli.Provenance.command() ==
           Lagrange.ModelAccess.Cli.Provenance.default_command() and
         (Lagrange.Env.get("LAGRANGE_INTEGRATION_CLI") ||
            Lagrange.Env.get("AXONN_INTEGRATION_CLI")) !=
           "1" do
      raise """
      Refusing to launch the agent CLI: MIX_ENV=test and LAGRANGE_INTEGRATION_CLI \
      is not "1".

      The `:integration_cli` tier is excluded by default and turned on by that
      one switch. Something reached this launch without it -- most often a
      `mix test --only <tag>` run, which un-excludes every module carrying
      <tag> including the ones also tagged `:integration_cli`. `--exclude
      integration_cli` does NOT narrow an `--only` run.

      To run the tier deliberately: `export CLAUDE_CODE_OAUTH_TOKEN=...`, then
      `LAGRANGE_INTEGRATION_CLI=1 mix test --only integration_cli`.
      """
    end
  end

  @doc false
  def launch(prompt, storage_path, workspace_path, opts) do
    with :ok <- refuse_unavailable(opts),
         :ok <- ensure_storage(storage_path),
         :ok <- ensure_confinable(storage_path, workspace_path, Keyword.get(opts, :egress)),
         {:ok, input} <- Input.create(storage_path) do
      # The FIFO writer opens before the child; `Input.discard/1` releases it
      # on every path, including ones that never launch.
      input = Input.open(input)

      try do
        launch_on(prompt, storage_path, workspace_path, input, opts)
      after
        Input.discard(input)
      end
    end
  end

  defp launch_on(prompt, storage_path, workspace_path, input, opts) do
    with {:ok, port_opts} <- port_options(storage_path, workspace_path, input.path, prompt, opts) do
      refuse_untiered_test_launch!()

      port =
        Port.open({:spawn_executable, Lagrange.ModelAccess.Cli.Launch.wrapper_path()}, port_opts)

      # The instruction is the first message on the channel, never an argument.
      :ok = Input.line(input, user_message(prompt, Keyword.get(opts, :references, [])))

      # Closed in `after` so every exit, including a crash, flushes the sink.
      sink = open_sink(opts, storage_path)

      try do
        drive(port, initial_state(opts, sink, input))
      after
        close_sink(sink)
        Lagrange.ModelAccess.Cli.Launch.terminate(port)
      end
    end
  end

  # Type first, as the harness writes its own messages.
  @doc false
  def user_message(prompt, references \\ [])

  def user_message(prompt, []), do: user_line(prompt)

  def user_message(prompt, references),
    do: user_line([%{"type" => "text", "text" => prompt} | references])

  defp user_line(content) do
    Jason.OrderedObject.new([
      {"type", "user"},
      {"message", Jason.OrderedObject.new([{"role", "user"}, {"content", content}])}
    ])
  end

  # Names an unwritable storage root before anything else touches disk. The
  # run's directory only; workspaces are created as repositories elsewhere.
  defp ensure_storage(storage_path) do
    File.mkdir_p!(storage_path)
    :ok
  rescue
    error in File.Error -> {:error, {:storage_unavailable, Exception.message(error)}}
  end

  # Uses the launch's own confinement options, so pre-flight and launch agree.
  defp ensure_confinable(storage_path, workspace_path, egress) do
    case ExSandbox.Hardening.Confinement.confine(
           {Lagrange.ModelAccess.Cli.Provenance.command(), []},
           Lagrange.ModelAccess.Cli.Launch.confinement_opts(
             storage_path,
             List.wrap(workspace_path)
           ) ++
             Lagrange.ModelAccess.Cli.Launch.egress_opts(egress)
         ) do
      {:ok, _spec} ->
        :ok

      {:error, {:cannot_enforce, capability, detail}} ->
        {:error, {:cannot_confine, capability, detail}}
    end
  end

  defp port_options(storage_path, workspace_path, input_path, prompt, opts) do
    # `:home` is derived like the prepared home, so argv and `TMPDIR` agree.
    args =
      Lagrange.ModelAccess.Cli.Args.invocation_args(
        prompt,
        opts
        |> Keyword.drop(@driver_opts)
        |> Keyword.put_new(:home, Lagrange.ModelAccess.Cli.Launch.agent_home(storage_path))
      )

    {:ok,
     Lagrange.ModelAccess.Cli.Launch.port_options(
       Lagrange.ModelAccess.Cli.Provenance.command(),
       args,
       storage_path: storage_path,
       workspace_path: workspace_path,
       egress: Keyword.get(opts, :egress),
       input: input_path,
       env: Keyword.get(opts, :env, [])
     )}
  rescue
    # Backstop so `invoke/3` keeps its typespec whatever it is handed.
    error in [ArgumentError, ErlangError, File.Error] ->
      {:error, {:launch_refused, Exception.message(error)}}
  end

  defp initial_state(opts, sink, input) do
    %{
      input: input,
      # `:running`, then `{:interrupting, at}` once an interrupt is sent, and
      # `{:closing, at}` once the input is closed; `at` is when that step's
      # grace runs out.
      phase: :running,
      interrupted: nil,
      halted: false,
      interrupt_grace_ms: Lagrange.ModelAccess.Cli.grace_ms(:interrupt_grace_ms),
      exit_grace_ms: Lagrange.ModelAccess.Cli.grace_ms(:exit_grace_ms),
      sink: sink,
      buffer: "",
      tail: "",
      events: [],
      received: 0,
      acknowledged: 0,
      last_at: now(),
      deadline_ms:
        Keyword.get(opts, :deadline_ms, Lagrange.ModelAccess.Cli.Events.no_output_deadline_ms()),
      on_event: Keyword.get(opts, :on_event),
      secrets: Lagrange.ModelAccess.Cli.Redact.redactable_secrets(Keyword.get(opts, :env, []))
    }
  end

  defp drive(port, state) do
    receive do
      {^port, {:data, data}} ->
        case absorb(port, data, state) do
          {:ok, state} ->
            drive(port, state)

          # The post-absorb `state`, so folded events are kept.
          {:error, reason, state} ->
            Lagrange.ModelAccess.Cli.Launch.terminate(port)
            interrupted(reason, state)
        end

      {^port, {:exit_status, status}} ->
        finish(state, status)

      @interrupt ->
        drive(port, interrupt(state, :interrupted))
    after
      wait_ms(state) ->
        expire(port, state)
    end
  end

  # The first escalation step. Only a running turn is interrupted.
  defp interrupt(%{phase: :running} = state, reason) do
    :ok =
      Input.line(state.input, %{
        "type" => "control_request",
        "request_id" => "lagrange-#{System.unique_integer([:positive])}",
        "request" => %{"subtype" => "interrupt"}
      })

    %{state | interrupted: reason, phase: {:interrupting, now() + state.interrupt_grace_ms}}
  end

  defp interrupt(state, _reason), do: state

  # Once the input closes, a stream-input child exits instead of waiting.
  defp close_input(%{phase: {:closing, _at}} = state), do: state

  defp close_input(state) do
    %{state | input: Input.close(state.input), phase: {:closing, now() + state.exit_grace_ms}}
  end

  defp wait_ms(%{phase: :running} = state), do: max(state.deadline_ms - idle_ms(state), 0)
  defp wait_ms(%{phase: {_step, at}}), do: max(at - now(), 0)

  defp absorb(port, data, state) do
    bytes = byte_size(data)

    state = %{state | received: state.received + bytes, last_at: now()}

    # Unconditionally and first: the wrapper stops sending after one window
    # of unacknowledged bytes.
    state = acknowledge(port, bytes, state)

    # Raw bytes, repaired in `detail/4`: a chunk can split a character.
    state = %{state | tail: keep_tail(state.tail <> data)}

    {lines, buffer} = Lagrange.ModelAccess.Cli.Events.split_lines(state.buffer <> data)

    fold_lines(lines, %{state | buffer: buffer})
  end

  # The counter moves only where the ack is sent, so a dropped ack cannot be
  # misreported as a quiet harness.
  defp acknowledge(_port, 0, state), do: state

  defp acknowledge(port, bytes, state) do
    :ok = Lagrange.ModelAccess.Cli.Events.acknowledge(port, bytes)
    %{state | acknowledged: state.acknowledged + bytes}
  end

  defp fold_lines([], state), do: {:ok, state}

  defp fold_lines([line | rest], state) do
    state = capture(line, state)

    # `agents/FR-264`: the line's meaning comes from the pure fold the
    # recording plays back through; only the effects are this driver's.
    case Lagrange.ModelAccess.Cli.Fold.classify(line) do
      # The reply to our interrupt is not part of the turn's events.
      :control_response ->
        fold_lines(rest, state)

      {:control_request, request} ->
        decline(request, state)
        fold_lines(rest, state)

      {:event, event} ->
        state = %{state | events: [event | state.events]}

        with :ok <- refuse_old_child(event),
             {:ok, state} <- relay(event, state) do
          fold_lines(rest, after_terminal(event, state))
        else
          {:error, reason} -> {:error, reason, state}
        end

      # Non-JSON lines are ordinary: stderr is merged into stdout.
      :skip ->
        fold_lines(rest, state)
    end
  end

  defp after_terminal(event, state) do
    if Wire.result([event]), do: close_input(state), else: state
  end

  # Always answered, or the child would block until the deadline. None is
  # expected under the configured permission posture.
  defp decline(request, state) do
    Logger.warning(
      "model-access: the agent CLI asked #{inspect(get_in(request, ["request", "subtype"]))} " <>
        "of the platform, which serves no control request; declined"
    )

    Input.line(state.input, %{
      "type" => "control_response",
      "response" => %{
        "subtype" => "error",
        "request_id" => request["request_id"],
        "error" => "the platform serves no control request"
      }
    })
  end

  # The raw record, every line including unparseable ones, redacted after
  # framing because a credential can straddle two port reads.
  defp capture(_line, %{sink: nil} = state), do: state

  defp capture(line, state) do
    %{
      state
      | sink: write_sink(state.sink, Lagrange.ModelAccess.Cli.Redact.redact(line, state.secrets))
    }
  end

  # The runtime version floor check, for binaries swapped after boot. The
  # `init` line precedes model output, so refusing here costs nothing.
  defp refuse_old_child(event) do
    if Wire.init?(event), do: check_version(event), else: :ok
  end

  # `Wire.raw/1`: `child_reported_version/1` reads string keys, which the
  # struct lacks. Only this driver may unwrap the adapter's observations.
  defp check_version(event) do
    if Lagrange.ModelAccess.Cli.Provenance.child_meets_version_floor?(Wire.raw(event)) do
      :ok
    else
      {:error,
       {:cli_version_below_floor,
        "the delegated CLI reported #{reported_version(event)}; this platform " <>
          "requires #{Lagrange.ModelAccess.Cli.Provenance.minimum_version()} or newer, because an older " <>
          "child does not forward a sub-agent's output and records a transcript " <>
          "that is quieter than the run with nothing saying so"}}
    end
  end

  defp reported_version(event) do
    case Lagrange.ModelAccess.Cli.Provenance.child_reported_version(Wire.raw(event)) do
      :unknown -> "no version at all"
      version -> version
    end
  end

  # Not called once the turn is halted: the caller's goal was reached once.
  defp relay(_event, %{halted: true} = state), do: {:ok, state}

  defp relay(event, state) do
    case emit(event, state.on_event) do
      :ok -> {:ok, state}
      {:halt, reason} -> {:ok, halt(state, reason)}
      {:error, reason} -> {:error, reason}
    end
  end

  # The child has done its job: it is interrupted like a stopped turn, so its
  # terminal line is read and metered, and the turn ends `{:halted, reason}`.
  defp halt(state, reason) do
    state = interrupt(state, {:halted, reason})
    %{state | halted: true, interrupted: {:halted, reason}}
  end

  defp emit(_event, nil), do: :ok

  # `{:halt, reason}` means the child has done its job. Any other answer is
  # ignored.
  defp emit(event, callback) when is_function(callback, 1) do
    case callback.(event) do
      {:halt, reason} -> {:halt, reason}
      _continue -> :ok
    end
  rescue
    error ->
      # Not propagated, so the caller still reaps the credential-holding child.
      {:error, {:on_event_raised, Exception.message(error)}}
  end

  defp emit(_event, other), do: {:error, {:on_event_not_a_function, inspect(other)}}

  # The no-output deadline enters the escalation at the interrupt, so a child
  # that can still answer ends with its own account.
  defp expire(port, %{phase: :running} = state) do
    case Lagrange.ModelAccess.Cli.Events.no_output_deadline(idle_ms(state), unacknowledged(state),
           deadline_ms: state.deadline_ms
         ) do
      # An early wake (a message raced the timeout): keep going, so a live
      # harness is not recorded `:unresponsive`.
      :running ->
        drive(port, state)

      {:expired, _reason} = expiry ->
        reason =
          {Lagrange.ModelAccess.Cli.Events.expiry_outcome(expiry),
           Lagrange.ModelAccess.Cli.Events.expiry_detail(expiry)}

        drive(port, interrupt(state, reason))
    end
  end

  # The interrupt went unanswered: close the input and give the child its
  # exit grace.
  defp expire(port, %{phase: {:interrupting, _at}} = state) do
    drive(port, close_input(state))
  end

  # The child outlived its exit grace: it is ended by force, and muontrap takes
  # everything it started with it.
  defp expire(port, %{phase: {:closing, _at}} = state) do
    Lagrange.ModelAccess.Cli.Launch.terminate(port)
    finish(state, nil)
  end

  # A turn the platform interrupted is reported as interrupted, whatever the
  # harness wrote, its own terminal event included.
  defp finish(%{interrupted: reason} = state, _status) when not is_nil(reason) do
    case fold_lines(flush(state.buffer), %{state | buffer: ""}) do
      {:error, _folding_reason, state} -> interrupted(reason, state)
      {:ok, state} -> interrupted(reason, state)
    end
  end

  defp finish(state, status) do
    # The terminal line may lack a trailing newline, so flush the buffer.
    case fold_lines(flush(state.buffer), %{state | buffer: ""}) do
      {:error, reason, state} ->
        interrupted(reason, state)

      {:ok, state} ->
        events = Enum.reverse(state.events)

        case terminal_text(events) do
          {:ok, text} ->
            # Classify a harness error result (e.g. "Not logged in") before
            # its text is handed on as a reply.
            case reported_failure(events, status, state, text) do
              nil -> {:ok, %{text: text, events: events}}
              named -> interrupted(named, state)
            end

          {:error, reason} ->
            interrupted(detail(reason, events, status, state), state)
        end
    end
  end

  defp flush(""), do: []
  defp flush(buffer), do: [buffer]

  defp terminal_text(events) do
    case Wire.reply_text(events) do
      {:ok, text} -> {:ok, text}
      reason when is_atom(reason) -> {:error, reason}
    end
  end

  # Carries byte count and exit status, which tell a silent child from one cut
  # off mid-line, plus `tail`, the child's own last words (non-JSON lines are
  # otherwise dropped). The tail bound is diagnostic, not a transcript limit.
  defp detail(reason, events, status, state) do
    base = base_detail(events, status, state)

    # The classifier reads the already-redacted tail.
    case Lagrange.ModelAccess.Cli.Events.harness_failure(status, base.tail) do
      {name, extra} -> {name, Map.merge(base, extra)}
      # "No terminal line, cause unknown" is a real state.
      :unnamed -> {reason, base}
    end
  end

  defp base_detail(events, status, state) do
    %{
      exit_status: status,
      events: length(events),
      bytes: state.received,
      tail: Lagrange.ModelAccess.Cli.Redact.printable_tail(state.tail, state.secrets)
    }
  end

  # A terminal line the harness itself flagged as an error, whose text names one
  # of the failures `harness_failure/2` knows. Gated on `is_error`, so a
  # successful reply mentioning "Not logged in" is not a failure.
  defp reported_failure(events, status, state, text) do
    if error_result?(events) do
      base = base_detail(events, status, state)

      case Lagrange.ModelAccess.Cli.Events.harness_failure(
             status,
             Lagrange.ModelAccess.Cli.Redact.redact(text, state.secrets)
           ) do
        {name, extra} -> {name, Map.merge(base, extra)}
        :unnamed -> nil
      end
    end
  end

  defp error_result?(events), do: Wire.failed?(events)

  defp keep_tail(captured) when byte_size(captured) <= @output_tail_bytes, do: captured

  defp keep_tail(captured) do
    binary_part(captured, byte_size(captured) - @output_tail_bytes, @output_tail_bytes)
  end

  # Every post-launch failure goes through here, carrying the events so the
  # invocation can be metered. Pre-launch refusals never do.
  defp interrupted(reason, state) do
    {:error, %Interruption{reason: reason, events: Enum.reverse(state.events)}}
  end

  defp unacknowledged(state), do: state.received - state.acknowledged

  defp idle_ms(state), do: now() - state.last_at

  defp now, do: System.monotonic_time(:millisecond)

  defp open_sink(opts, storage_path) do
    case Keyword.get(opts, :raw_sink) do
      nil ->
        nil

      module ->
        case module.open(
               storage_path,
               Keyword.get(opts, :capture_raw_stream?, false),
               Keyword.get(opts, :raw_record)
             ) do
          nil -> nil
          device -> {module, device}
        end
    end
  end

  defp write_sink({module, device}, line) do
    case module.write(device, line) do
      nil -> nil
      device -> {module, device}
    end
  end

  defp close_sink(nil), do: :ok
  defp close_sink({module, device}), do: module.close(device)
end
