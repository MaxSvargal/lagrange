defmodule Gatehouse.OpenSpec.HooksCheck do
  @moduledoc """
  Runs every `PreToolUse` hook a Claude Code session in a project would run
  on a `Bash` call over a fixed corpus of read-only commands, and names each
  hook that refuses one (`verification/FR-1052`). A hook that guards paths
  by a command's text refuses a harmless read; the `readonly` step over the
  diff is the path guard instead.

  The hooks come from the project's `.claude/settings.json` and
  `.claude/settings.local.json`, the user's `settings.json` under
  `CLAUDE_CONFIG_DIR` (else `~/.claude`), and the `hooks.json` of each plugin
  those settings enable, located through the user's
  `plugins/installed_plugins.json`. The corpus names a file under each
  `readonly:` glob and each write verb inside a longer word, searches the
  text `git commit`, and quotes each `person_gated:` word list. A hook refuses
  by exiting 2, by a `decision: "block"` or a `permissionDecision: "deny"`
  answer, or by giving no answer within the bound, 10 s.
  """

  @bound 10_000
  @verbs ~w(rm mv cp tee touch chmod ln write commit push)

  @type hook :: %{source: String.t(), command: String.t(), plugin_root: Path.t() | nil}
  @type finding :: %{
          source: String.t(),
          command: String.t(),
          input: String.t(),
          reason: String.t()
        }
  @type report :: %{hooks: [hook()], inputs: [String.t()]}

  @doc """
  Runs the hooks over the corpus in `root`. `config_dir:` is the user's
  Claude directory, `globs:` the `readonly:` globs, `bound:` the time each
  run may take in ms.
  """
  @spec run(Path.t(), keyword()) :: {:ok, report()} | {:error, [finding()]}
  def run(root, opts \\ []) do
    config_dir = Keyword.get_lazy(opts, :config_dir, &config_dir/0)
    globs = Keyword.get_lazy(opts, :globs, fn -> readonly(root) end)
    bound = Keyword.get(opts, :bound, @bound)

    hooks = hooks(root, config_dir)
    inputs = corpus(root, globs)

    findings =
      for hook <- hooks,
          input <- inputs,
          reason = refusal(hook, input, root, bound),
          do: Map.merge(Map.take(hook, [:source, :command]), %{input: input, reason: reason})

    if findings == [], do: {:ok, %{hooks: hooks, inputs: inputs}}, else: {:error, findings}
  end

  @doc "The text of a passing report or of one finding."
  @spec describe(report() | finding()) :: String.t()
  def describe(%{hooks: hooks, inputs: inputs}) do
    Enum.join(
      [
        "hooks check: #{length(hooks)} Bash hooks passed #{length(inputs)} read-only commands"
        | Enum.map(hooks, &"  hook #{&1.source}: #{&1.command}") ++
            Enum.map(inputs, &"  ran: #{&1}")
      ],
      "\n"
    )
  end

  def describe(%{source: source, command: command, input: input, reason: reason}),
    do: "#{source}: `#{command}` refuses `#{input}`: #{reason}"

  # The user's Claude directory: `CLAUDE_CONFIG_DIR`, else `~/.claude`.
  @spec config_dir() :: Path.t()
  defp config_dir do
    case System.get_env("CLAUDE_CONFIG_DIR") do
      dir when dir in [nil, ""] -> Path.expand("~/.claude")
      dir -> dir
    end
  end

  defp readonly(root), do: List.wrap(Gatehouse.Config.get(:readonly, [], root))

  # The read-only commands the hooks are run on.
  @spec corpus(Path.t(), [String.t()]) :: [String.t()]
  defp corpus(root, globs) do
    paths = Enum.map(globs, &example(root, &1))

    Enum.flat_map(paths, &["cat #{&1}", "git log --oneline -1 -- #{&1}"]) ++
      Enum.map(@verbs, &"grep -rn #{&1}_count lib") ++
      ["grep -rn 'git commit' docs"] ++ Enum.flat_map(gated(root), &quoted/1)
  end

  defp gated(root), do: Gatehouse.OpenSpec.settings(root)[:person_gated]

  defp quoted(words) do
    text = Enum.join(words, " ")
    [~s(echo "#{text}"), "grep -rn '#{text}' docs"]
  end

  defp example(root, glob) do
    root
    |> Path.join(glob)
    |> Path.wildcard()
    |> Enum.filter(&File.regular?/1)
    |> Enum.sort()
    |> case do
      [file | _] -> Path.relative_to(file, root)
      [] -> String.replace(glob, ~r{\*\*/?|\*}, "x")
    end
  end

  # The `Bash` `PreToolUse` hooks a session in `root` runs.
  @spec hooks(Path.t(), Path.t()) :: [hook()]
  defp hooks(root, config_dir) do
    settings =
      for file <- [
            Path.join(config_dir, "settings.json"),
            Path.join(root, ".claude/settings.json"),
            Path.join(root, ".claude/settings.local.json")
          ],
          data = read_json(file),
          do: {file, data}

    from_settings = Enum.flat_map(settings, fn {file, data} -> bash_hooks(data, file, nil) end)
    from_settings ++ Enum.flat_map(enabled(settings), &plugin_hooks(&1, root, config_dir))
  end

  defp enabled(settings) do
    settings
    |> Enum.reduce(%{}, fn {_, data}, acc -> Map.merge(acc, map(data["enabledPlugins"])) end)
    |> Enum.filter(fn {_, on} -> on == true end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  defp plugin_hooks(name, root, config_dir) do
    installed = read_json(Path.join(config_dir, "plugins/installed_plugins.json")) || %{}

    case install_path(map(installed["plugins"])[name], root) do
      nil ->
        []

      path ->
        manifest = read_json(Path.join(path, ".claude-plugin/plugin.json")) || %{}

        (["hooks/hooks.json"] ++ declared(manifest["hooks"]))
        |> Enum.map(&Path.expand(&1, path))
        |> Enum.uniq()
        |> Enum.flat_map(&bash_hooks(read_json(&1), "plugin #{name}", path))
    end
  end

  defp install_path(entries, root) when is_list(entries) do
    entries
    |> Enum.filter(&(is_map(&1) and &1["projectPath"] in [nil, root]))
    |> Enum.find_value(& &1["installPath"])
  end

  defp install_path(%{} = entry, root), do: install_path([entry], root)
  defp install_path(_, _), do: nil

  defp declared(path) when is_binary(path), do: [path]
  defp declared(paths) when is_list(paths), do: Enum.filter(paths, &is_binary/1)
  defp declared(_), do: []

  defp bash_hooks(nil, _source, _plugin_root), do: []

  defp bash_hooks(data, source, plugin_root) do
    events = map(data["hooks"])

    for group <- List.wrap(events["PreToolUse"]),
        is_map(group),
        matches_bash?(group["matcher"]),
        hook <- List.wrap(group["hooks"]),
        is_map(hook),
        hook["type"] == "command",
        is_binary(hook["command"]),
        do: %{source: source, command: hook["command"], plugin_root: plugin_root}
  end

  defp matches_bash?(matcher) when matcher in [nil, "", "*"], do: true

  defp matches_bash?(matcher) when is_binary(matcher) do
    case Regex.compile("^(?:" <> matcher <> ")$") do
      {:ok, regex} -> Regex.match?(regex, "Bash")
      {:error, _} -> matcher == "Bash"
    end
  end

  defp matches_bash?(_), do: false

  defp map(%{} = map), do: map
  defp map(_), do: %{}

  defp read_json(file) do
    with {:ok, text} <- File.read(file),
         {:ok, data} when is_map(data) <- JSON.decode(text) do
      data
    else
      _ -> nil
    end
  end

  defp refusal(hook, input, root, bound) do
    payload =
      JSON.encode!(%{
        session_id: "gatehouse-hooks-check",
        transcript_path: "",
        cwd: root,
        permission_mode: "default",
        hook_event_name: "PreToolUse",
        tool_name: "Bash",
        tool_input: %{command: input, description: "read-only probe"}
      })

    env =
      [{"CLAUDE_PROJECT_DIR", root}] ++
        if(hook.plugin_root, do: [{"CLAUDE_PLUGIN_ROOT", hook.plugin_root}], else: [])

    case bounded(hook.command, payload, root, env, bound) do
      :timeout -> "no answer within #{bound} ms"
      {2, output} -> "exit 2: " <> first_line(output)
      {0, output} -> denied(output)
      {_status, _output} -> nil
    end
  end

  defp denied(output) do
    case JSON.decode(String.trim(output)) do
      {:ok, %{"decision" => "block"} = answer} ->
        "blocked: " <> to_string(answer["reason"])

      {:ok, %{"hookSpecificOutput" => %{"permissionDecision" => "deny"} = answer}} ->
        "denied: " <> to_string(answer["permissionDecisionReason"])

      _ ->
        nil
    end
  end

  defp first_line(output) do
    case String.split(String.trim(output), "\n", parts: 2) do
      [""] -> "no message"
      [line | _] -> line
    end
  end

  defp bounded(command, payload, cwd, env, bound) do
    Gatehouse.TempPath.with_path("hooks-check", fn input ->
      File.write!(input, payload)

      port =
        Port.open({:spawn_executable, System.find_executable("bash")}, [
          :binary,
          :exit_status,
          :stderr_to_stdout,
          args: ["-c", ~s(exec bash -c "$0" < "$1"), command, input],
          cd: cwd,
          env: Enum.map(env, fn {key, value} -> {~c"#{key}", ~c"#{value}"} end)
        ])

      # ⚠️ A hook that exits at once can close the port before it is asked for its pid; its
      # exit status is then already in the mailbox and there is no tree left to kill.
      pid =
        case Port.info(port, :os_pid) do
          {:os_pid, pid} -> pid
          nil -> nil
        end

      deadline = System.monotonic_time(:millisecond) + bound

      collect(port, pid, deadline, [])
    end)
  end

  defp collect(port, pid, deadline, acc) do
    left = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, data}} -> collect(port, pid, deadline, [acc, data])
      {^port, {:exit_status, status}} -> {status, IO.iodata_to_binary(acc)}
    after
      left ->
        kill_tree(pid)
        drain(port)
        :timeout
    end
  end

  defp drain(port) do
    receive do
      {^port, {:exit_status, _}} -> :ok
      {^port, {:data, _}} -> drain(port)
    after
      2000 -> :ok
    end
  end

  defp kill_tree(nil), do: :ok

  defp kill_tree(root) do
    {out, _} = System.cmd("ps", ["-A", "-o", "pid=,ppid="])

    children =
      for line <- String.split(out, "\n"),
          [pid, ppid] <- [String.split(line)],
          do: {String.to_integer(ppid), String.to_integer(pid)}

    pids = descend([root], Enum.group_by(children, &elem(&1, 0), &elem(&1, 1)), [])
    System.cmd("kill", ["-9" | Enum.map(pids, &Integer.to_string/1)], stderr_to_stdout: true)
  end

  defp descend([], _children, acc), do: acc

  defp descend([pid | rest], children, acc),
    do: descend(Map.get(children, pid, []) ++ rest, children, [pid | acc])
end
