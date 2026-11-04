defmodule Gatehouse.Maintain do
  @moduledoc """
  The maintenance pass behind `mix lagrange.maintain` (`testing/FR-302`):
  on a new local branch `maintenance/<date>`, each step of `.gatehouse.exs`
  `maintain: [steps:]` runs and its changes become one commit once `gate:`
  passes; a failing step is left out and named. It never pushes or merges,
  and the branch it started from ends where it was. A step that runs
  `mix deps.*` is left out while `deps` or `_build` is a symlink shared with
  other checkouts, and `mix deps.get` brings `deps` back to the lock whenever
  rolling back a step or returning to the start branch changes `mix.lock`.
  The `deps.update` step rewrites a prebuilt template's lock with its writer
  in the same commit, so that lock's own check passes there (`testing/FR-938`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.Maintain.Delete

  @steps [
    {"ceilings",
     run: ["mix gatehouse.complexity --write", "mix gatehouse.surface --write"], keep: :lowering},
    {"deps.update",
     run: [
       "mix deps.update --all",
       "mix deps.unlock --unused",
       "test ! -d docker/sandbox-prewarm || mix lagrange_gen.prewarm.lock --write"
     ]},
    {"codemap", run: ["mix gatehouse.codemap --write"]},
    {"unused surface", run: ["mix gatehouse.surface --write"], keep: :report},
    {"registries", run: ["mix gatehouse.registries"], keep: :report},
    {"dead functions", keep: :deletions}
  ]
  @tail 60

  @type summary :: %{
          branch: String.t(),
          commits: [%{step: String.t(), sha: String.t()}],
          failed: [%{step: String.t(), reason: String.t()}],
          reports: [%{step: String.t(), output: String.t(), added: [String.t()]}]
        }

  @doc """
  Runs the pass in `root`. `opts`: `:date`, `:steps`, `:gate` and `:fix`
  (each defaulting to `.gatehouse.exs`'s, then the built-in ones) and
  `:dead`, a function of `root` listing the dead functions to delete.
  """
  @spec run(Path.t(), keyword()) :: {:ok, summary()} | {:error, String.t()}
  def run(root, opts \\ []) do
    config = Keyword.merge(Gatehouse.Config.section(:maintain, root), opts)
    branch = "maintenance/" <> Date.to_iso8601(config[:date] || Date.utc_today())

    with :ok <- clean(root),
         :ok <- absent(root, branch),
         {:ok, start} <- start(root) do
      {_, 0} = git(root, ["switch", "-q", "-c", branch])
      empty = %{branch: branch, commits: [], failed: [], reports: []}

      summary =
        config
        |> Keyword.get(:steps, @steps)
        |> Enum.reduce(empty, &step(&1, &2, root, config))
        |> Map.update!(:commits, &Enum.reverse/1)
        |> Map.update!(:failed, &Enum.reverse/1)
        |> Map.update!(:reports, &Enum.reverse/1)

      matching_lock(root, fn -> {_, 0} = git(root, ["switch", "-q" | start]) end)
      write_summary(root, summary)
      {:ok, summary}
    end
  end

  @doc "The built-in steps, which `.gatehouse.exs` `maintain: [steps:]` replaces."
  @spec steps() :: [{String.t(), keyword()}]
  def steps, do: @steps

  @doc "The summary as text, one line per commit, left-out step and report."
  @spec text(summary()) :: String.t()
  def text(summary) do
    commits = for c <- summary.commits, do: "commit #{c.sha} #{c.step}\n"
    failed = for f <- summary.failed, do: "left out #{f.step}: #{f.reason}\n"

    reports =
      for r <- summary.reports,
          do: "report #{r.step}\n#{Enum.map(r.added, &"  new #{&1}\n")}#{indent(r.output)}"

    IO.iodata_to_binary(["branch #{summary.branch}\n", commits, failed, reports])
  end

  defp clean(root) do
    case git(root, ["status", "--porcelain"]) do
      {"", 0} -> :ok
      {paths, 0} -> {:error, "the working tree has uncommitted changes:\n" <> paths}
      {out, _} -> {:error, "not a git checkout: " <> out}
    end
  end

  defp absent(root, branch) do
    case git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> branch]) do
      {_, 0} -> {:error, "#{branch} already exists; delete it or wait a day"}
      _absent -> :ok
    end
  end

  defp start(root) do
    case git(root, ["symbolic-ref", "-q", "--short", "HEAD"]) do
      {name, 0} ->
        {:ok, [String.trim(name)]}

      _detached ->
        {:ok, ["--detach", root |> git(["rev-parse", "HEAD"]) |> elem(0) |> String.trim()]}
    end
  end

  defp step({name, step}, summary, root, config) do
    case {shared(root, step), Keyword.get(step, :keep, :all)} do
      {[_ | _] = links, _keep} -> left_out(name, shared_reason(links), summary, root)
      {[], keep} -> step(name, step, keep, summary, root, config)
    end
  end

  defp step(name, step, keep, summary, root, config) do
    case keep do
      :report -> report(name, step, summary, root)
      :deletions -> deletions(name, summary, root, config)
      keep -> change(name, step, keep, summary, root, config)
    end
  end

  defp change(name, step, keep, summary, root, config) do
    with :ok <- commands(Keyword.get(step, :run, []), root),
         :ok <- if(keep == :lowering, do: lower(root), else: :ok) do
      settle(name, "Maintain: #{name}", summary, root, config)
    else
      {:error, reason} -> left_out(name, reason, summary, root)
    end
  end

  defp report(name, step, summary, root) do
    output =
      for command <- Keyword.get(step, :run, []) do
        {out, status} = shell(command, root)
        "#{command} (exit #{status})\n#{tail(out)}"
      end

    {diff, 0} = git(root, ["diff", "-U0"])

    added =
      for "+" <> line <- String.split(diff, "\n"), not String.starts_with?(line, "++"), do: line

    reset(root)
    entry = %{step: name, output: Enum.join(output, "\n"), added: added}
    %{summary | reports: [entry | summary.reports]}
  end

  defp deletions(_name, summary, root, config) do
    dead = Keyword.get(config, :dead, &Delete.dead/1)
    fix = Keyword.get(config, :fix, [])

    Enum.reduce(dead.(root), summary, fn function, acc ->
      label = "delete #{inspect(function.module)}.#{function.name}/#{function.arity}"

      with :ok <- Delete.apply(root, function),
           :ok <- commands(fix, root) do
        settle(label, "Maintain: " <> label, acc, root, config)
      else
        {:error, reason} -> left_out(label, reason, acc, root)
      end
    end)
  end

  defp settle(name, subject, summary, root, config) do
    gate = List.wrap(Keyword.get(config, :gate, "mix precommit"))

    with true <- changed?(root),
         :ok <- commands(gate, root),
         {_, 0} <- git(root, ["add", "-A"]),
         {_, 0} <- git(root, ["commit", "-q", "-m", subject]) do
      {sha, 0} = git(root, ["rev-parse", "--short", "HEAD"])
      %{summary | commits: [%{step: name, sha: String.trim(sha)} | summary.commits]}
    else
      false -> summary
      {:error, reason} -> left_out(name, reason, summary, root)
      {out, _status} -> left_out(name, "the commit was refused:\n" <> tail(out), summary, root)
    end
  end

  defp left_out(name, reason, summary, root) do
    reset(root)
    %{summary | failed: [%{step: name, reason: reason} | summary.failed]}
  end

  defp commands(commands, root) do
    Enum.reduce_while(commands, :ok, fn command, :ok ->
      case shell(command, root) do
        {_, 0} -> {:cont, :ok}
        {out, status} -> {:halt, {:error, "#{command} exited #{status}:\n" <> tail(out)}}
      end
    end)
  end

  defp lower(root) do
    {names, 0} = git(root, ["diff", "--name-only", "-z"])
    {_, 0} = git(root, ["clean", "-fdq"])

    for path <- String.split(names, <<0>>, trim: true) do
      {old, 0} = git(root, ["show", "HEAD:" <> path])
      new = File.read!(Path.join(root, path))

      kept =
        if String.ends_with?(path, ".ceiling"), do: lowest(old, new), else: removals(old, new)

      File.write!(Path.join(root, path), kept)
    end

    :ok
  end

  defp lowest(old, new) do
    rows = for line <- lines(new), {key, n} <- [measure(line)], into: %{}, do: {key, {n, line}}

    old
    |> lines()
    |> Enum.flat_map(fn line ->
      case {measure(line), line} do
        {nil, line} -> [line]
        {{key, n}, line} -> lower_row(Map.get(rows, key), n, line)
      end
    end)
    |> unlines()
  end

  defp lower_row(nil, _old, _line), do: []
  defp lower_row({new, line}, old, _old_line) when new < old, do: [line]
  defp lower_row(_new, _old, line), do: [line]

  defp measure(line) do
    case Regex.run(~r/^([^#\d]*?)(\d+)/, line) do
      [_, key, n] -> {String.trim(key), String.to_integer(n)}
      nil -> nil
    end
  end

  defp removals(old, new) do
    counts = new |> lines() |> Enum.frequencies()

    {kept, _} =
      Enum.flat_map_reduce(lines(old), counts, fn line, counts ->
        case Map.get(counts, line, 0) do
          0 -> {[], counts}
          n -> {[line], Map.put(counts, line, n - 1)}
        end
      end)

    unlines(kept)
  end

  defp lines(text), do: String.split(text, "\n", trim: true)
  defp unlines(lines), do: Enum.map_join(lines, &(&1 <> "\n"))

  defp shared(root, step) do
    if Enum.any?(Keyword.get(step, :run, []), &String.contains?(&1, "mix deps.")),
      do: Enum.filter(["deps", "_build"], &symlink?(Path.join(root, &1))),
      else: []
  end

  defp symlink?(path), do: match?({:ok, %File.Stat{type: :symlink}}, File.lstat(path))

  defp shared_reason(links),
    do:
      "skipped: #{Enum.join(links, " and ")} is a symlink shared with other checkouts; " <>
        "give this checkout its own copy to update dependencies"

  defp changed?(root), do: git(root, ["status", "--porcelain"]) |> elem(0) != ""

  defp reset(root) do
    matching_lock(root, fn ->
      {_, 0} = git(root, ["reset", "-q", "--hard", "HEAD"])
      {_, 0} = git(root, ["clean", "-fdq"])
    end)
  end

  defp matching_lock(root, fun) do
    lock = Path.join(root, "mix.lock")
    before = File.read(lock)
    fun.()
    if File.read(lock) != before, do: shell("mix deps.get", root)
    :ok
  end

  defp write_summary(root, summary) do
    path = Path.join([root, "_build", "maintenance", Path.basename(summary.branch) <> ".txt"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text(summary))
  end

  defp shell(command, root),
    do: System.cmd("sh", ["-c", command], cd: root, stderr_to_stdout: true)

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp tail(out),
    do: out |> String.split("\n", trim: true) |> Enum.take(-@tail) |> Enum.join("\n")

  defp indent(""), do: ""
  defp indent(text), do: text |> String.split("\n") |> Enum.map_join(&"  #{&1}\n")
end
