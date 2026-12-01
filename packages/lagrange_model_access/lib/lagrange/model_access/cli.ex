defmodule Lagrange.ModelAccess.Cli do
  @moduledoc """
  The port-driving loop that gets an answer out of the local agent CLI.
  The `Cli.*` modules decide what to launch; this one drives the port.

  Easy to get silently wrong:

    * The ack. muontrap stops delivering output after 10240 unacknowledged
      bytes, so `Cli.Events.acknowledge/2` runs on every chunk.
    * Line reassembly. `Cli.Events.split_lines/1` holds the partial tail
      uncapped, so a long `result` line is never truncated.
    * `confine/3` raises on a host lacking `bwrap`/`sandbox-exec`, so it is
      pre-flighted and answered as `{:cannot_confine, capability, detail}`.

  `:text` is `result["result"]` from the terminal event, the same line that
  carries `usage`, so text and accounting agree. Without that line this
  returns a named error carrying a bounded, redacted tail of the output.

  `opts[:on_event]` sees each event as it arrives (tool-call transcripts) but
  must never accumulate usage, and does not make `invoke/3` stream.

  Two invocations of one run share a home that is wiped on launch, so the
  home is held with a cluster-wide `:global` lock; a second caller gets
  `{:error, {:agent_home_busy, path}}` rather than blocking. A storage root
  shared by two separate clusters is outside this guard.
  """
  @moduledoc tier: :public

  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.Storage.Filesystem

  @behaviour Lagrange.ModelAccess.Cli.Driver

  @doc """
  Runs one interaction through the locally installed agent CLI.

  ## Options

    * `:env` — credentials as `{name, value}` pairs, set on the child only.
    * `:on_event` — 1-arity function called with each decoded event.
      Answering `{:halt, reason}` ends the child, and the invocation is
      interrupted with `{:halted, reason}`.
    * `:deadline_ms` — overrides `Cli.Events.no_output_deadline_ms/0`.
    * `:reference_attachments` -- `{tenant_id, summaries}` of the files the
      brief carried, sent on the first message (`Lagrange.ModelAccess.Cli.References`).
    * `:tools`, `:session_id`, `:resume_session_id`, `:max_turns`,
      `:max_budget_usd`, `:fast` — passed to `Cli.Args.invocation_args/2`.

  `:storage_path` and `:cd` are refused: the platform derives both, and a
  caller-set `:cd` would start a confined child outside its boundary.
  """
  @impl Lagrange.ModelAccess.Cli.Driver
  def invoke(prompt, %{storage_path: storage_path} = paths, opts) when is_binary(prompt) do
    # ⚠️ Filled first so a platform credential is among the redacted secrets.
    opts =
      opts
      |> Keyword.put_new(:kind, Lagrange.ModelAccess.Cli.Codex.kind(Keyword.get(opts, :provider)))
      |> Lagrange.ModelAccess.Cli.References.put()
      |> Invoke.with_provider()
      |> Invoke.opts(Invoke.credential_sources())

    with :ok <- refuse_supplied_storage_path(opts),
         :ok <- refuse_supplied_cd(opts) do
      exclusively(storage_path, fn ->
        Lagrange.ModelAccess.Cli.Stream.launch(prompt, storage_path, Map.get(paths, :cwd), opts)
      end)
    end
  end

  def invoke(prompt, _paths, _opts) when is_list(prompt) do
    {:error, {:unsupported_prompt_shape, :message_list}}
  end

  @doc """
  Whether a launch begun now would find a credential: either kind's, since a
  tier may fall back across kinds (`model-access/FR-080`). Neither names both.
  """
  @impl Lagrange.ModelAccess.Cli.Driver
  def availability do
    case {availability(:claude_cli), availability(:codex_cli)} do
      {%{available?: true} = claude, _codex} ->
        claude

      {_claude, %{available?: true} = codex} ->
        codex

      {claude, codex} ->
        Lagrange.ModelAccess.Backend.unavailable(
          __MODULE__,
          :unauthenticated,
          "claude_cli: #{claude.detail}; codex_cli: #{codex.detail}"
        )
    end
  end

  @doc """
  Whether a launch of `kind` begun now would find its credential: the
  platform's own sources (`Invoke.credential_sources/0`) for `:claude_cli`,
  the host's sign-in file for `:codex_cli`.
  """
  @impl Lagrange.ModelAccess.Cli.Driver
  def availability(:codex_cli), do: Lagrange.ModelAccess.Cli.CodexAuth.availability()

  def availability(_claude) do
    []
    |> Invoke.opts(Invoke.credential_sources())
    |> Lagrange.ModelAccess.Backend.invocation_availability()
  end

  @doc """
  Interrupts the invocation `pid` (the `invoke/3` caller) is running.

  The loop sends an interrupt request, waits `interrupt_grace_ms` for the
  terminal event, closes input, waits `exit_grace_ms`, then kills the child.
  The invocation answers `{:error, %Interruption{}}` with every event written.
  A process with no invocation in flight ignores the message. Graces are config:

      config :lagrange_model_access, Lagrange.ModelAccess.Backend.DelegatedCli,
        interrupt_grace_ms: 10_000,
        exit_grace_ms: 5_000
  """
  @spec interrupt(pid()) :: :ok
  def interrupt(pid) when is_pid(pid) do
    send(pid, {__MODULE__, :interrupt})
    :ok
  end

  @doc """
  One of the two graces `interrupt/1` escalates through, from
  `config :lagrange_model_access, Lagrange.ModelAccess.Backend.DelegatedCli`.
  """
  @spec grace_ms(:interrupt_grace_ms | :exit_grace_ms) :: non_neg_integer()
  def grace_ms(:interrupt_grace_ms), do: configured_grace(:interrupt_grace_ms, 10_000)
  def grace_ms(:exit_grace_ms), do: configured_grace(:exit_grace_ms, 5_000)

  @doc """
  The longest an interrupted invocation takes to end by itself: both graces.
  """
  @spec escalation_ms() :: non_neg_integer()
  def escalation_ms, do: grace_ms(:interrupt_grace_ms) + grace_ms(:exit_grace_ms)

  defp configured_grace(key, default) do
    Lagrange.ModelAccess.Backend.DelegatedCli
    |> Lagrange.ModelAccess.Config.of()
    |> Keyword.get(key, default)
  end

  @doc """
  Drops an interrupt that reached the calling process after its invocation
  ended, so it cannot interrupt the next one.
  """
  @spec flush_interrupts() :: :ok
  def flush_interrupts do
    receive do
      {__MODULE__, :interrupt} -> flush_interrupts()
    after
      0 -> :ok
    end
  end

  defp refuse_supplied_storage_path(opts) do
    if Keyword.has_key?(opts, :storage_path) do
      {:error, {:storage_path_not_caller_supplied, Filesystem}}
    else
      :ok
    end
  end

  defp refuse_supplied_cd(opts) do
    if Keyword.has_key?(opts, :cd) do
      {:error, {:working_directory_not_caller_supplied, Filesystem}}
    else
      :ok
    end
  end

  @pre_launch_refusals [
    :unavailable,
    :agent_home_busy,
    :cannot_confine,
    :storage_unavailable,
    :launch_refused,
    :storage_path_not_caller_supplied,
    # ⚠️ `:environment_missing` is raised by the caller before `invoke/3` runs.
    :working_directory_not_caller_supplied,
    :environment_missing,
    :unsupported_prompt_shape
  ]

  @doc """
  Whether `reason` was produced before any child process existed.

  Such reasons spent nothing, so no `Lagrange.Metering.AccountingGap` is written.
  Matched on the tag, since each reason carries its own detail.
  """
  @impl true
  @spec pre_launch_refusal?(term()) :: boolean()
  def pre_launch_refusal?(reason) when reason in @pre_launch_refusals, do: true
  def pre_launch_refusal?({tag, _detail}) when tag in @pre_launch_refusals, do: true
  def pre_launch_refusal?({tag, _detail, _more}) when tag in @pre_launch_refusals, do: true
  def pre_launch_refusal?(_reason), do: false

  @doc """
  Opens a port running `command` with `args` as a confined child: the
  boundary, egress and cgroup a delegated launch gets. `opts` as
  `Lagrange.ModelAccess.Cli.Launch.port_options/3`. Close it with
  `close_confined/1`.
  """
  @spec open_confined(String.t(), [String.t()], keyword()) :: port()
  def open_confined(command, args, opts),
    do:
      Port.open(
        {:spawn_executable, Launch.wrapper_path()},
        Launch.port_options(command, args, opts)
      )

  @doc """
  The MuonTrap launch for `program` with `args`, confined to `dir` with no
  network, for a product running its own host program (`platform/FR-133/S4`).
  """
  @spec confine(String.t(), [String.t()], String.t()) ::
          {:ok, Launch.confined()} | {:error, {:cannot_enforce, atom(), String.t()}}
  defdelegate confine(program, args, dir), to: Launch

  @doc "Ends a port `open_confined/3` opened, and the child's descendants with it."
  @spec close_confined(port()) :: :ok
  def close_confined(port) do
    Launch.terminate(port)
    :ok
  end

  @doc """
  Runs `fun` holding `storage_path`'s agent home, cluster-wide, or answers
  `{:error, {:agent_home_busy, storage_path}}`. Both backend kinds take it.
  """
  @spec exclusively(String.t(), (-> result)) :: result | {:error, {:agent_home_busy, String.t()}}
        when result: term()
  def exclusively(storage_path, fun) do
    lock = {{__MODULE__, storage_path}, self()}
    nodes = [node() | Node.list()]

    if :global.set_lock(lock, nodes, 0) do
      try do
        fun.()
      after
        :global.del_lock(lock, nodes)
      end
    else
      {:error, {:agent_home_busy, storage_path}}
    end
  end
end
