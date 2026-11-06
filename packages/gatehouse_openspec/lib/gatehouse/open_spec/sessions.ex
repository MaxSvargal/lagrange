defmodule Gatehouse.OpenSpec.Sessions do
  @moduledoc """
  The session ingest: reads the agent harness's transcripts, top-level
  sessions and the subagents under them, whose working directory is a
  worktree of the checkout, into `Gatehouse.Events`: per agent its token
  use and list price once per message (`agent_usage`, `coding-loop/FR-168`),
  its hand-back, resumes, nudges, questions and stalls
  (`agent_reliability`, `coding-loop/FR-170`), and for a top-level
  session each wait on the person's answer (`wait`, `coding-loop/FR-169`).
  A second run adds only what grew. No message, prompt or tool input is
  kept.
  """
  @moduledoc tier: :public

  alias Gatehouse.Events
  alias Gatehouse.OpenSpec.Sessions.{Figures, Transcript}

  @never_ask ["Do not stop to ask", "never ask"]
  @stall_minutes 15

  @doc """
  Ingests the transcripts under `dir:` (`CLAUDE_CONFIG_DIR` of `env:`, else
  `~/.claude`, then `projects`) for the checkout at `root`. `prices:` and
  `prices_as_of:` override `.gatehouse.exs`; `env:` and `test:` pass to
  `Gatehouse.Events.append/4`. Returns the number of `agent_usage`,
  `agent_reliability` and `wait` events written and of agents read.
  """
  @spec ingest(Path.t(), keyword()) ::
          {:ok,
           %{
             usage: non_neg_integer(),
             reliability: non_neg_integer(),
             waits: non_neg_integer(),
             agents: non_neg_integer()
           }}
          | {:error, String.t()}
  def ingest(root, opts \\ []) do
    case common_dir(root) do
      nil -> {:error, "sessions not ingested: #{root} is not in git"}
      common -> root |> agents(common, opts) |> record(root, opts)
    end
  end

  defp agents(root, common, opts) do
    dir = Keyword.get_lazy(opts, :dir, fn -> default_dir(Keyword.get(opts, :env, %{})) end)
    ours? = ours_fun(root, common)
    settings = settings(root)

    for {file, kind} <- Transcript.list(dir),
        cwd = Transcript.first_cwd(file),
        ours?.(cwd) do
      {change, task, ctx} = lane_context(cwd)

      file
      |> Transcript.read(kind, cwd, settings)
      |> Map.merge(%{change: change, task: task, ctx: ctx, lane_file?: ctx == "lane"})
    end
  end

  defp record(agents, root, opts) do
    prices = price_table(root, opts)
    existing = Events.read(root, with_test: true)
    seen = seen(existing)
    known = MapSet.new(existing, & &1["id"])

    reported =
      for %{"kind" => "lane_reported", "lane" => lane} <- existing,
          into: MapSet.new(),
          do: lane

    sends = Transcript.sends(agents)

    written =
      for agent <- agents,
          {kind, data, meta} <-
            Figures.events(agent, Map.get(seen, agent.id, 0), prices, sends, reported),
          not MapSet.member?(known, meta.id),
          do: {kind, write(root, agent, kind, data, meta, opts)}

    case Enum.find(written, &match?({_, {:error, _}}, &1)) do
      nil ->
        counts = Enum.frequencies_by(written, &elem(&1, 0))

        {:ok,
         %{
           usage: Map.get(counts, "agent_usage", 0),
           reliability: Map.get(counts, "agent_reliability", 0),
           waits: Map.get(counts, "wait", 0),
           agents: length(agents)
         }}

      {_, error} ->
        error
    end
  end

  defp settings(root) do
    section = Gatehouse.Config.get(:sessions, [], root)

    %{
      markers: Enum.map(section[:never_ask] || @never_ask, &String.downcase/1),
      stall_ms: (section[:stall_minutes] || @stall_minutes) * 60_000
    }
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

  # The message count each agent's usage events already hold.
  defp seen(existing) do
    for %{"kind" => "agent_usage", "data" => %{"agent" => agent, "messages" => n}} <- existing,
        reduce: %{} do
      acc -> Map.update(acc, agent, n, &(&1 + n))
    end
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

  defp write(root, agent, kind, data, meta, opts) do
    context = %{
      "lane" => agent.branch,
      "change" => agent.change,
      "task" => agent.task,
      "actor" => if(agent.kind == :subagent, do: "subagent", else: "orchestrator"),
      "model" => meta.model,
      "effort" => meta.effort,
      "sha" => nil,
      "ctx" => agent.ctx
    }

    at =
      case DateTime.from_iso8601(meta.at || "") do
        {:ok, at, _} -> at
        _ -> DateTime.utc_now()
      end

    Events.append(root, kind, data,
      source: "sessions",
      env: Keyword.get(opts, :env, %{}),
      at: at,
      context: context,
      id: meta.id,
      test: Keyword.get_lazy(opts, :test, fn -> Events.test_run?() end)
    )
  end

  defp lane_context(cwd) do
    with true <- File.dir?(cwd),
         %{"ctx" => "lane"} = context <- Events.context(cwd, %{}) do
      {context["change"], context["task"], "lane"}
    else
      _ -> {nil, nil, "inferred"}
    end
  end
end
