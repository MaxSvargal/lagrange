defmodule Lagrange.Loop.MainStatic do
  @moduledoc """
  The main static watch (`coding-loop/FR-10188`): once per tip of the base,
  the static steps of `Gatehouse.StaticCheck` judge that tip, kept in
  `lagrange/main-static` under the common git directory; a red tip is a main
  repair at once (`red/1`, read by `Lagrange.Loop.MainRepair`). A red whose
  findings all lie outside the task's diff is `red_main` (`coding-loop/FR-10187`):
  its run parks with the kind `red_main` and `answer/2` resumes it by
  `rule:red-main` once a tip it did not park on is green.
  """
  @moduledoc tier: :internal

  require Ash.Query
  require Logger

  alias Lagrange.Loop.{Decide, Git, Warm}
  alias Lagrange.Loop.Store.{Event, TaskRun}

  @rule "rule:red-main"
  @tail 40

  @doc """
  The files of `findings` when every finding names a file and none is in
  `touched`, else `nil`. A failing test is the diff's wherever its file lies
  (`coding-loop/FR-811`).
  """
  @spec outside([map()], [String.t()]) :: [String.t()] | nil
  def outside([_ | _] = findings, touched) do
    files = Enum.map(findings, &(&1[:file] || &1["file"]))

    if not Enum.any?(findings, &((&1[:step] || &1["step"]) == "test")) and
         Enum.all?(files, &(is_binary(&1) and String.trim_leading(&1, "./") not in touched)),
       do: Enum.uniq(files)
  end

  def outside(_findings, _touched), do: nil

  @doc """
  Starts the judgement of the tip of `base` in `root` with `check` (`fn root,
  tip -> :ok | {:error, log} end`) off the tick and returns; `judged/1` reads
  its verdict on a later tick. One check per root runs at a time.
  `{:started, tip}`, `:running` while a check holds the root, `:known` for a
  tip already judged, `:off` without a check, or `{:error, reason}`.
  """
  @spec tick(Path.t(), String.t(), (Path.t(), String.t() -> term()) | nil | false) ::
          {:started, String.t()} | :running | :known | :off | {:error, term()}
  def tick(_root, _base, check) when check in [nil, false], do: :off

  def tick(root, base, check) do
    case Git.commit(root, base) do
      nil ->
        {:error, "no commit at #{base}"}

      tip ->
        cond do
          match?(%{sha: ^tip}, judged(root)) -> :known
          Warm.held?(lock(root)) -> :running
          true -> start(root, tip, check)
        end
    end
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp start(root, tip, check) do
    File.mkdir_p!(Path.dirname(lock(root)))
    {:ok, _} = Task.start(fn -> judge(root, tip, check) end)
    {:started, tip}
  end

  defp judge(root, tip, check) do
    with :ok <- Warm.take_lock(lock(root)) do
      try do
        unless match?(%{sha: ^tip}, judged(root)) do
          case check.(root, tip) do
            :ok -> write(root, tip, "green", "")
            {:error, log} when is_binary(log) -> write(root, tip, "red", tail(log))
            other -> Logger.warning("main static check of #{tip} did not run: #{inspect(other)}")
          end
        end
      after
        Warm.release_lock(lock(root))
      end
    end
  end

  @doc "The judged tip of `root`: `%{sha:, status:, log:}`, or `nil`."
  @spec judged(Path.t()) :: %{sha: String.t(), status: String.t(), log: String.t()} | nil
  def judged(root) do
    with {:ok, text} <- File.read(path(root)),
         [head | log] <- String.split(text, "\n"),
         [sha, status] <- String.split(head, "\t") do
      %{sha: sha, status: status, log: Enum.join(log, "\n")}
    else
      _ -> nil
    end
  end

  @doc "The red proof of the judged tip, `%{sha:, log:}`, for the main repair; `nil` when green."
  @spec red(Path.t()) :: %{sha: String.t(), log: String.t()} | nil
  def red(root) do
    case judged(root) do
      %{status: "red", sha: sha, log: log} -> %{sha: sha, log: "static steps red:\n" <> log}
      _ -> nil
    end
  end

  @doc """
  Records `resume` by `rule:red-main` on each waiting `red_main` run of
  `root` once the tip of `base` is judged green and is not the base it parked on.
  """
  @spec answer(Path.t(), String.t()) :: [String.t()]
  def answer(root, base) do
    with %{sha: tip, status: "green"} <- judged(root),
         ^tip <- Git.commit(root, base) do
      runs =
        TaskRun
        |> Ash.Query.for_read(:in_repo, %{repo_root: root})
        |> Ash.Query.filter(state == :waiting and kind == "red_main")
        |> Ash.read!()

      at = parked_at(Enum.map(runs, & &1.id))

      for run <- runs, at[run.id] != tip do
        Decide.decide(root, {:run, run.id}, "resume",
          by: :orchestrator,
          person: @rule,
          surface: "watch"
        )

        run.id
      end
    else
      _ -> []
    end
  end

  defp parked_at([]), do: %{}

  defp parked_at(ids) do
    Event
    |> Ash.Query.filter(task_run_id in ^ids and kind == "verdict")
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!()
    |> Map.new(&{&1.task_run_id, &1.data["base"]})
  end

  @doc """
  The host's check of `tip`: the static steps in a detached checkout kept at
  `lagrange/main-static-tree` under the common git directory, on `root`'s deps.
  """
  @spec check(Path.t(), String.t()) :: :ok | {:error | :lost | :tree, String.t()}
  def check(root, tip) do
    dir = Path.join(common(root), "lagrange/main-static-tree")

    {at, args} =
      if File.dir?(dir),
        do: {dir, ["checkout", "-q", "--force", "--detach", tip]},
        else: {root, ["worktree", "add", "-q", "--detach", dir, tip]}

    case Git.run(at, args) do
      {:ok, _} ->
        Gatehouse.StaticCheck.run(
          dir,
          [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(root, "deps")}],
          &Lagrange.Loop.Spawn.cmd(&1, &2, [deadline: 3_600_000] ++ &3)
        )

      {:error, {_, out}} ->
        {:tree, out}
    end
  end

  defp write(root, tip, status, log) do
    File.mkdir_p!(Path.dirname(path(root)))
    File.write!(path(root), "#{tip}\t#{status}\n#{log}")
    {:judged, tip, status}
  end

  defp path(root), do: Path.join(common(root), "lagrange/main-static")

  defp lock(root), do: path(root) <> ".lock"

  defp common(root),
    do: Git.run!(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"])

  defp tail(log), do: log |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")
end
