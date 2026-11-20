defmodule Lagrange.ModelAccess.Cli.Args do
  @moduledoc """
  The argv a delegated invocation is launched with.

  Pure: nothing here touches the filesystem, and the only configuration read is
  this module's own block (`max_arg_bytes/0`) and the model pins
  (`Lagrange.ModelAccess.Pins`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Prompt.Boundary
  alias Lagrange.ModelAccess.Catalog
  alias Lagrange.ModelAccess.Pins
  alias Lagrange.ModelAccess.ToolNames

  # Half the host's `ARG_MAX`: argv and envp share one ceiling and `MuonTrap`
  # prepends its own arguments, so this errs on the safe side.
  @max_arg_bytes 524_288

  # Linux's `MAX_ARG_STRLEN`, a per-argument ceiling counted with the NUL,
  # independent of the total. macOS has no such limit, so it never shows up
  # on a developer machine.
  @max_arg_string_bytes 131_072

  # See `permission_mode/1`; sound only behind the confinement.
  @default_permission_mode "bypassPermissions"

  @doc """
  Builds the CLI argument list for one invocation.

  There is no `--cwd` flag; the working directory is `MuonTrap`'s `:cd`. `:cd`
  is where the CLI starts, not a boundary: this is a control-plane process
  outside the sandbox namespace, so confinement is the only boundary. `:cd`
  defaults to the storage path because a confined CLI cannot start from
  outside its permit path.

  Output-shape flags (not pins, since they neutralise nothing host-specific):

    * `--verbose` -- without it the `system/init` line carrying `apiKeySource`
      and the model identity never arrives.
    * `--include-partial-messages` -- the source of text deltas
      (`Lagrange.ModelAccess.Cli.Events.block_deltas/1`). Additive: the
      `assistant` envelope still carries the whole message, so whole-message
      consumers are unaffected.
    * `--forward-subagent-text` -- without it a sub-agent's turns never reach
      the parent stream. Needs a child at or above the minimum version.
      Forwarded turns arrive whole on envelopes carrying `parent_tool_use_id`,
      never as deltas.

  `:session_id` emits `--session-id <uuid>`, preset before launch (must be a
  valid UUID). `:resume_session_id` emits `--resume <id>` instead, to
  continue a stage that hit its turn limit. Passing both raises `ArgumentError`:
  one names a session that must not exist, the other one that must.

  The pins from `pinned_config_args/1` are always emitted.

  The prompt is not on argv: the list ends in a bare `-p` and the prompt goes
  on stdin as the first `stream-json` `user` message, because Linux refuses
  any single argument of 131072 bytes or more.

  Raises `ArgumentError` before spawning when the composed size exceeds
  `max_arg_bytes/0` or any argument exceeds the per-argument ceiling, since
  `execve` would fail with `E2BIG` and look like a silent harness.
  """
  @spec invocation_args(String.t(), keyword()) :: [String.t()]
  def invocation_args(prompt, opts \\ []) when is_binary(prompt) do
    ([
       "--input-format",
       "stream-json",
       "--output-format",
       "stream-json",
       "--verbose",
       "--include-partial-messages",
       "--forward-subagent-text"
     ] ++
       pinned_config_args(opts) ++
       model_args(opts) ++
       session_arg(opts) ++
       budget_args(opts) ++
       fast_args(opts) ++
       schema_args(opts) ++
       ["-p"])
    |> refuse_if_oversized(prompt, opts)
  end

  defp model_args(opts) do
    selection = Pins.selection(opts)

    [model: "--model", effort: "--effort", fallback_model: "--fallback-model"]
    |> Enum.flat_map(fn {key, flag} ->
      case Map.fetch!(selection, key) do
        nil -> []
        value -> [flag, to_string(value)]
      end
    end)
  end

  @doc """
  The largest argument list this platform will hand to `execve`, in bytes.

  A constant, not a probe: there is no BEAM accessor for `ARG_MAX`, and the
  kernel's figure covers argv plus the environment plus `MuonTrap`'s own
  arguments, so it would need discounting anyway. The default is half the
  host ceiling, refusing earlier than the kernel would. Override it with

      config :lagrange_model_access, Lagrange.ModelAccess.Cli.Args,
        max_arg_bytes: 262_144

  or per call with `:max_arg_bytes`.

  The model has its own, separate prompt-size limit (`"Prompt is too long"`),
  so moving bytes to stdin is no substitute for shrinking an oversized prompt.
  """
  @spec max_arg_bytes() :: pos_integer()
  def max_arg_bytes do
    __MODULE__
    |> Lagrange.ModelAccess.Config.of()
    |> Keyword.get(:max_arg_bytes, @max_arg_bytes)
  end

  @doc """
  The size of an argument list as the kernel counts it.

  Counts one NUL terminator per element on top of its `byte_size/1`.
  """
  @spec arg_bytes([String.t()]) :: non_neg_integer()
  def arg_bytes(args) when is_list(args),
    do: Enum.reduce(args, 0, fn arg, total -> total + byte_size(arg) + 1 end)

  # Raises rather than returning `{:error, _}` so no caller can ignore it;
  # `Lagrange.ModelAccess.Cli.Stream.port_options/4` rescues it into
  # `{:error, {:launch_refused, message}}`. The prompt counts although it
  # travels on stdin: the model refuses an oversized prompt either way.
  defp refuse_if_oversized(args, prompt, opts) do
    limit = Keyword.get(opts, :max_arg_bytes, max_arg_bytes())
    size = arg_bytes(args) + byte_size(prompt) + 1

    if size > limit do
      raise ArgumentError,
            "the composed invocation is #{size} bytes, over the #{limit}-byte maximum this " <>
              "platform will spawn. `execve` refuses an oversized argument list with E2BIG " <>
              "before the child runs, which reports as a harness that produced nothing. " <>
              "⚠️ Shrink what is being sent; moving it off the argument list does not help, " <>
              "because the model refuses the same bytes"
    end

    refuse_oversized_argument(args)
  end

  # Separate from the total because the remedy differs: move it to stdin or a
  # file rather than shrink it.
  defp refuse_oversized_argument(args) do
    case Enum.find(args, &(byte_size(&1) + 1 > @max_arg_string_bytes)) do
      nil ->
        args

      arg ->
        raise ArgumentError,
              "one argument of the composed invocation is #{byte_size(arg) + 1} bytes, at or " <>
                "over the #{@max_arg_string_bytes}-byte ceiling Linux puts on a single argument " <>
                "(MAX_ARG_STRLEN). `execve` refuses it with E2BIG whatever the total, and the " <>
                "child never runs. Deliver it on stdin or in a file rather than on the argument list"
    end
  end

  @doc """
  The flags that make the invocation the same on every host.

  Unpinned, a spawn inherits the operator's tools, slash commands, agents,
  plugins, MCP servers and skills, so the same prompt is a different program
  on every machine.

    * `--strict-mcp-config` + `--mcp-config` -- no operator MCP server starts.
      A caller may name the platform's own server through `:mcp_config`.
      Redundant with the per-tenant home, but kept as an explicit statement in
      case `HOME` ever points somewhere populated.
    * `--setting-sources ""` -- loads no user, project or local settings. The
      empty value must reach `execve` as a real empty argument; through a
      word-splitting shell the next flag is consumed as its value. A caller
      that runs in a product's checkout passes `:setting_sources` (such as
      `"project"`) to load that checkout's settings and hooks.
    * `--tools` -- the built-in tool set. Defaults to `"default"` (all
      built-ins); a role that knows what it needs passes `:tools`.
    * `--disallowedTools` -- `:disallowed_tools`, built-ins taken out of the
      `"default"` set (`model-access/FR-030`) and platform tools refused under
      their current name (`model-access/FR-059`); absent when empty.
    * `--permission-mode` -- see `permission_mode/1`; decides whether the tools
      can be used rather than merely offered.
    * `--append-system-prompt` -- `:system`'s layers (the platform preamble
      and the role's identity), then, with `:home`, a short statement of the
      child's scratch directory and boundary.

  Pinning is for determinism and does not fix the intermittent
  pre-first-byte startup stall, which is a remote request hanging during
  startup and is unrelated to MCP config, confinement, prompt or environment.
  `no_output_deadline/3` is what guards against it. Built-in agents are not
  pinnable here and vary per CLI version.
  """
  @spec pinned_config_args(keyword()) :: [String.t()]
  def pinned_config_args(opts \\ []) do
    tools =
      case Keyword.get(opts, :tools, "default") do
        list when is_list(list) -> Enum.join(list, ",")
        other -> to_string(other)
      end

    [
      "--strict-mcp-config",
      "--mcp-config",
      mcp_config(opts),
      "--setting-sources",
      Keyword.get(opts, :setting_sources, ""),
      "--tools",
      tools
    ] ++
      disallowed_tools_args(opts) ++ permission_mode_args(opts) ++ system_prompt_args(opts)
  end

  defp disallowed_tools_args(opts) do
    case Keyword.get(opts, :disallowed_tools) do
      [_ | _] = names ->
        current = names |> Enum.map(&ToolNames.current/1) |> Enum.uniq()
        ["--disallowedTools", Enum.join(current, ",")]

      _none ->
        []
    end
  end

  defp system_prompt_args(opts) do
    case Enum.reject(List.wrap(Keyword.get(opts, :system)) ++ boundary(opts), &(&1 in [nil, ""])) do
      [] -> []
      parts -> ["--append-system-prompt", Enum.join(parts, "\n\n")]
    end
  end

  # Tells the child where its scratch is and that paths outside its boundary
  # are refused. Advisory only; ignored denials are classified in
  # `Lagrange.ModelAccess.Cli.Events`. Omitted without `:home`.
  #
  # ⚠️ Path-free (`agents/FR-279`): it names `$TMPDIR`, never the run's path,
  # so every run's system prompt is the same and the provider caches it.
  defp boundary(opts) do
    case Keyword.get(opts, :home) do
      home when is_binary(home) -> [Boundary.statement()]
      _ -> []
    end
  end

  @doc """
  The permission posture this invocation states, rather than inherits.

  Defaults to `bypassPermissions`. Unstated, a headless `-p` run has nobody to
  ask, denies its own file writes and shell commands, and still reports
  `success`, so a stage can finish green having written nothing.
  `acceptEdits` is not enough either: it allows file tools but still denies
  `Bash`.

  This is sound only because confinement is the boundary:
  `Launch.confine/4` raises rather than launching unconfined. A call site that
  launches the CLI without confinement must not carry this default.

  `:permission_mode` replaces the value; `false` omits the flag (no role should
  choose that). Unknown values pass through; the CLI owns the valid set.
  """
  @spec permission_mode(keyword()) :: String.t() | false
  def permission_mode(opts \\ []) do
    case Keyword.get(opts, :permission_mode, @default_permission_mode) do
      false -> false
      mode -> to_string(mode)
    end
  end

  # The servers a launch holds are only the ones its caller named (the
  # platform's own, for a designer), never the operator's.
  defp mcp_config(opts) do
    case Keyword.get(opts, :mcp_config) do
      %{"mcpServers" => servers} = config when is_map(servers) -> Jason.encode!(config)
      _none -> ~s({"mcpServers":{}})
    end
  end

  defp permission_mode_args(opts) do
    case permission_mode(opts) do
      false -> []
      mode -> ["--permission-mode", mode]
    end
  end

  defp session_arg(opts) do
    case {Keyword.get(opts, :session_id), Keyword.get(opts, :resume_session_id)} do
      {nil, nil} ->
        []

      {id, nil} ->
        ["--session-id", to_string(id)]

      {nil, id} ->
        ["--resume", to_string(id)]

      {preset, resume} ->
        raise ArgumentError,
              "an invocation may name a new session or resume an existing one, not both: " <>
                "session_id: #{inspect(preset)}, resume_session_id: #{inspect(resume)}. " <>
                "A continuation resumes and passes no session_id; a first launch presets one."
    end
  end

  @doc """
  The flags that ask for fast output (`model-access/FR-077`): when `:fast`
  is `true` and `Catalog.fast?/2` holds for the selected model and
  `:provider`, the session's `fastMode` setting through `--settings`.
  """
  @spec fast_args(keyword()) :: [String.t()]
  def fast_args(opts) do
    if Keyword.get(opts, :fast) == true and
         Catalog.fast?(Pins.selection(opts).model, Keyword.get(opts, :provider)),
       do: ["--settings", ~s({"fastMode":true})],
       else: []
  end

  # `--json-schema` adds the CLI's `StructuredOutput` tool; the terminal
  # `result` carries its value as `structured_output`. Emitted only when asked.
  defp schema_args(opts) do
    case Keyword.get(opts, :json_schema) do
      nil -> []
      schema when is_map(schema) -> ["--json-schema", Jason.encode!(schema)]
    end
  end

  # `--max-turns` is undocumented but enforced (`error_max_turns`). The CLI
  # does not validate its value, so the integer guard is ours: a non-integer
  # would silently disable the bound.
  defp budget_args(opts) do
    turns =
      case Keyword.get(opts, :max_turns) do
        n when is_integer(n) and n > 0 -> ["--max-turns", Integer.to_string(n)]
        _ -> []
      end

    budget =
      case Keyword.get(opts, :max_budget_usd) do
        n when is_number(n) and n > 0 -> ["--max-budget-usd", to_string(n)]
        _ -> []
      end

    turns ++ budget
  end
end
