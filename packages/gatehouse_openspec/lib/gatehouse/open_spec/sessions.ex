defmodule Gatehouse.OpenSpec.Sessions do
  @moduledoc """
  The session ingest (`coding-loop/FR-168`): reads the agent harness's
  transcripts, top-level sessions and the subagents under them, whose
  working directory is a worktree of the checkout, and appends one
  `agent_usage` event per agent to `Gatehouse.Events` with its tokens
  counted once per message id, its model, effort, tool uses, first and
  last time, whether it finished and its parent. USD comes from the
  `prices:` table of `.gatehouse.exs`, dated by `prices_as_of:`; a model
  the table does not price gets a null. An agent already ingested with
  the same message count adds nothing, and a grown one adds one event for
  its new messages. No message, prompt or tool input is kept.
  """
  @moduledoc tier: :public

  alias Gatehouse.Events

  @kinds ~w(input cache_write cache_read output)
  @price_keys %{
    "input" => :input,
    "cache_write" => :cache_write,
    "cache_read" => :cache_read,
    "output" => :output
  }

  @doc """
  Ingests the transcripts under `dir:` (`$CLAUDE_CONFIG_DIR/projects`, else
  `~/.claude/projects`) for the checkout at `root`. `prices:` and
  `prices_as_of:` override `.gatehouse.exs`; `env:` and `test:` pass to
  `Gatehouse.Events.append/4`. Returns the events written and the agents
  read.
  """
  @spec ingest(Path.t(), keyword()) ::
          {:ok, %{events: non_neg_integer(), agents: non_neg_integer()}} | {:error, String.t()}
  def ingest(root, opts \\ []) do
    case common_dir(root) do
      nil ->
        {:error, "sessions not ingested: #{root} is not in git"}

      common ->
        env = Keyword.get_lazy(opts, :env, &System.get_env/0)
        dir = Keyword.get_lazy(opts, :dir, fn -> default_dir(env) end)
        prices = price_table(root, opts)
        ours? = ours_fun(root, common)
        seen = seen(root)

        agents =
          for {file, kind} <- transcripts(dir),
              cwd = first_cwd(file),
              ours?.(cwd),
              do: read_agent(file, kind, cwd)

        results =
          for agent <- agents,
              event = delta(agent, Map.get(seen, agent.id, 0), prices),
              do: write(root, agent, event, opts)

        case Enum.find(results, &match?({:error, _}, &1)) do
          nil -> {:ok, %{events: length(results), agents: length(agents)}}
          error -> error
        end
    end
  end

  defp default_dir(env) do
    base = env["CLAUDE_CONFIG_DIR"] || Path.join(System.user_home!(), ".claude")
    Path.join(base, "projects")
  end

  defp price_table(root, opts) do
    {table, as_of} =
      if Keyword.has_key?(opts, :prices),
        do: {opts[:prices], opts[:prices_as_of]},
        else:
          {Gatehouse.Config.get(:prices, %{}, root),
           Gatehouse.Config.get(:prices_as_of, nil, root)}

    {table || %{}, if(as_of, do: to_string(as_of))}
  end

  # The message count each agent's events already hold.
  defp seen(root) do
    for %{"data" => %{"agent" => agent, "messages" => n}} <-
          Events.read(root, kind: "agent_usage", with_test: true),
        reduce: %{} do
      acc -> Map.update(acc, agent, n, &(&1 + n))
    end
  end

  defp transcripts(dir) do
    sessions = for file <- Path.wildcard(Path.join([dir, "*", "*.jsonl"])), do: {file, :session}

    subagents =
      for file <- Path.wildcard(Path.join([dir, "*", "*", "subagents", "agent-*.jsonl"])),
          do: {file, :subagent}

    Enum.sort(sessions) ++ Enum.sort(subagents)
  end

  defp first_cwd(file) do
    file
    |> File.stream!()
    |> Enum.find_value(fn line ->
      case JSON.decode(line) do
        {:ok, %{"cwd" => cwd}} when is_binary(cwd) -> cwd
        _ -> nil
      end
    end)
  end

  # A working directory belongs to the checkout when it shares its common
  # git directory; one since removed, when it sat beside a worktree of the
  # checkout outside the system temporary directory.
  defp ours_fun(root, common) do
    parents =
      for worktree <- worktrees(root),
          worktree != Path.expand(root),
          not String.starts_with?(worktree, tmp()),
          into: MapSet.new(),
          do: Path.dirname(worktree)

    fn cwd ->
      if File.dir?(cwd),
        do: common_dir(cwd) == common,
        else: MapSet.member?(parents, Path.dirname(cwd))
    end
  end

  defp tmp, do: Path.expand(System.tmp_dir!()) <> "/"

  defp worktrees(root) do
    case System.cmd("git", ~w(worktree list --porcelain), cd: root, stderr_to_stdout: true) do
      {out, 0} -> for "worktree " <> path <- String.split(out, "\n"), do: path
      _ -> []
    end
  end

  defp common_dir(dir) do
    case System.cmd("git", ~w(rev-parse --path-format=absolute --git-common-dir),
           cd: dir,
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp read_agent(file, kind, cwd) do
    acc = %{lines: [], order: [], messages: %{}, session: nil, branch: nil}

    acc =
      file
      |> File.stream!()
      |> Enum.reduce(acc, fn line, acc ->
        case JSON.decode(line) do
          {:ok, %{} = entry} -> take(acc, entry)
          _ -> acc
        end
      end)

    meta = meta(file, kind)

    %{
      id: agent_id(file, kind),
      kind: kind,
      cwd: cwd,
      branch: acc.branch,
      parent: if(kind == :subagent, do: meta["parentAgentId"] || acc.session),
      finished: meta["finished"],
      order: Enum.reverse(acc.order),
      messages: acc.messages
    }
  end

  defp take(acc, entry) do
    acc = %{
      acc
      | session: acc.session || entry["sessionId"],
        branch: acc.branch || entry["gitBranch"]
    }

    case entry do
      %{"type" => "assistant", "message" => %{"id" => id, "usage" => %{} = usage} = message} ->
        previous = Map.get(acc.messages, id)
        order = if previous, do: acc.order, else: [id | acc.order]

        tools =
          for %{"type" => "tool_use", "id" => tool} <- List.wrap(message["content"]),
              into: (previous && previous.tools) || MapSet.new(),
              do: tool

        record = %{
          usage: usage,
          model: message["model"],
          effort: entry["effort"] || (previous && previous.effort),
          first: (previous && previous.first) || entry["timestamp"],
          last: entry["timestamp"] || (previous && previous.last),
          tools: tools
        }

        %{acc | order: order, messages: Map.put(acc.messages, id, record)}

      _ ->
        acc
    end
  end

  defp agent_id(file, :session), do: Path.basename(file, ".jsonl")

  defp agent_id(file, :subagent),
    do: file |> Path.basename(".jsonl") |> String.replace_prefix("agent-", "")

  defp meta(file, :subagent) do
    with {:ok, text} <- File.read(String.replace_suffix(file, ".jsonl", ".meta.json")),
         {:ok, %{} = meta} <- JSON.decode(text) do
      meta
    else
      _ -> %{}
    end
  end

  defp meta(_file, :session), do: %{}

  # The event for the messages past the `seen` an agent's events hold, or
  # nil when there are none.
  defp delta(agent, seen, {table, as_of}) do
    case Enum.drop(agent.order, seen) do
      [] ->
        nil

      ids ->
        records = Enum.map(ids, &agent.messages[&1])

        tokens =
          Map.new(@kinds, &{&1, Enum.sum(Enum.map(records, fn r -> count(r.usage, &1) end))})

        model = top_model(records)

        data =
          Map.merge(tokens, %{
            "agent" => agent.id,
            "parent" => agent.parent,
            "messages" => length(ids),
            "seen" => seen + length(ids),
            "usd" => usd(tokens, table[model]),
            "prices_as_of" => as_of,
            "tool_uses" => records |> Enum.map(&MapSet.size(&1.tools)) |> Enum.sum(),
            "first" =>
              records |> Enum.map(& &1.first) |> Enum.reject(&is_nil/1) |> Enum.min(fn -> nil end),
            "last" =>
              records |> Enum.map(& &1.last) |> Enum.reject(&is_nil/1) |> Enum.max(fn -> nil end),
            "finished" => agent.finished
          })

        %{data: data, model: model, effort: top(Enum.map(records, & &1.effort))}
    end
  end

  defp count(usage, "input"), do: usage["input_tokens"] || 0
  defp count(usage, "cache_write"), do: usage["cache_creation_input_tokens"] || 0
  defp count(usage, "cache_read"), do: usage["cache_read_input_tokens"] || 0
  defp count(usage, "output"), do: usage["output_tokens"] || 0

  # The model with the most output tokens.
  defp top_model(records) do
    records
    |> Enum.group_by(& &1.model, &count(&1.usage, "output"))
    |> Enum.max_by(fn {_model, outputs} -> Enum.sum(outputs) end, fn -> {nil, []} end)
    |> elem(0)
  end

  defp top(values) do
    case values
         |> Enum.reject(&is_nil/1)
         |> Enum.frequencies()
         |> Enum.max_by(&elem(&1, 1), fn -> nil end) do
      {value, _} -> value
      nil -> nil
    end
  end

  # USD per million tokens of each kind; nil unless the row prices all four.
  defp usd(tokens, %{} = row) do
    prices = for kind <- @kinds, do: {tokens[kind], Map.get(row, @price_keys[kind])}

    if Enum.all?(prices, fn {_n, price} -> is_number(price) end),
      do: Float.round(Enum.sum(for {n, price} <- prices, do: n * price) / 1_000_000, 8),
      else: nil
  end

  defp usd(_tokens, nil), do: nil

  defp write(root, agent, event, opts) do
    {change, task, ctx} = lane_context(agent.cwd)

    context = %{
      "lane" => agent.branch,
      "change" => change,
      "task" => task,
      "actor" => if(agent.kind == :subagent, do: "subagent", else: "orchestrator"),
      "model" => event.model,
      "effort" => event.effort,
      "sha" => nil,
      "ctx" => ctx
    }

    at =
      case DateTime.from_iso8601(event.data["last"] || "") do
        {:ok, at, _} -> at
        _ -> DateTime.utc_now()
      end

    Events.append(root, "agent_usage", event.data,
      source: "sessions",
      env: Keyword.get(opts, :env, %{}),
      at: at,
      context: context,
      id: Events.id({"agent_usage", agent.id, event.data["seen"]}),
      test: Keyword.get_lazy(opts, :test, fn -> Events.test_run?() end)
    )
  end

  defp lane_context(cwd) do
    if File.dir?(cwd) do
      case Events.context(cwd, %{}) do
        %{"ctx" => "lane"} = context -> {context["change"], context["task"], "lane"}
        _ -> {nil, nil, "inferred"}
      end
    else
      {nil, nil, "inferred"}
    end
  end
end
