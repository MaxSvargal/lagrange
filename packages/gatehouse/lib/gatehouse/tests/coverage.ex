defmodule Gatehouse.Tests.Coverage do
  @moduledoc """
  The coverage map of `testing/FR-1381`: which repository modules each test
  file executed, and what each app ran outside every test module.

  Attribution is a pure reducer over cover readings (module name to call
  count), each with the test module events it answers. Whatever grew since
  the last reading counts for every test file that was running before those
  events or starts in them, and for the app's load set when none was running
  before them. Every event but the first came while the reading was taken, so
  a file that finished in one of these counts for the next growth too. What
  the first reading already counts is in the load set.
  Module names are kept as strings so a map read back creates no atoms.

  The merged map lives in git under `refs/gatehouse/coverage` as a
  parentless commit holding `map.etf`, so every clone that fetches the ref
  holds the one current map.
  """

  @ref "refs/gatehouse/coverage"
  @version 1
  @identity [
    {"GIT_AUTHOR_NAME", "gatehouse"},
    {"GIT_AUTHOR_EMAIL", "gatehouse@localhost"},
    {"GIT_COMMITTER_NAME", "gatehouse"},
    {"GIT_COMMITTER_EMAIL", "gatehouse@localhost"}
  ]

  @type reading :: %{String.t() => non_neg_integer()}
  @type event ::
          {:module_started, module(), Path.t()}
          | {:module_finished, module(), Path.t()}
          | :suite_finished

  @type part :: %{app: String.t(), tests: %{Path.t() => [String.t()]}, load: [String.t()]}

  @doc "A fresh attribution for `app` from the first `reading`, with `loaded` modules in the load set."
  @spec new(keyword()) :: map()
  def new(opts) do
    opts = Keyword.validate!(opts, app: "", reading: %{}, loaded: [])

    %{
      app: opts[:app],
      last: opts[:reading],
      running: %{},
      late: [],
      tests: %{},
      load: MapSet.new(Enum.concat(opts[:loaded], grown(%{}, opts[:reading])))
    }
  end

  @doc "Attributes the growth from the last reading to `reading`, then applies the events."
  @spec step(map(), event() | [event()], reading()) :: map()
  def step(state, events, reading) do
    events = List.wrap(events)
    started = for {:module_started, _name, file} <- events, do: file

    late = for {:module_finished, _name, file} <- Enum.drop(events, 1), do: file

    state = attribute(state, grown(state.last, reading), started ++ state.late)
    Enum.reduce(events, %{state | last: reading, late: late}, &apply_event(&2, &1))
  end

  @doc "The recorded part of one VM: sorted module lists per test file and for the load set."
  @spec part(map()) :: part()
  def part(state) do
    %{
      app: state.app,
      tests: Map.new(state.tests, fn {file, mods} -> {file, Enum.sort(mods)} end),
      load: Enum.sort(state.load)
    }
  end

  @doc "Merges parts from several VMs: unions per test file, and per app for the load sets."
  @spec merge([part()]) :: %{tests: map(), load: map()}
  def merge(parts) do
    tests =
      parts
      |> Enum.flat_map(& &1.tests)
      |> Enum.reduce(%{}, fn {file, mods}, acc ->
        Map.update(acc, file, MapSet.new(mods), &MapSet.union(&1, MapSet.new(mods)))
      end)

    load =
      Enum.reduce(parts, %{}, fn part, acc ->
        Map.update(acc, part.app, MapSet.new(part.load), &MapSet.union(&1, MapSet.new(part.load)))
      end)

    %{tests: sorted(tests), load: sorted(load)}
  end

  defp sorted(map), do: Map.new(map, fn {key, set} -> {key, Enum.sort(set)} end)

  defp grown(last, reading) do
    for {mod, count} <- reading, count > Map.get(last, mod, 0), do: mod
  end

  defp attribute(state, [], _started), do: state

  defp attribute(%{running: running, late: late} = state, grown, started) do
    state =
      if running == %{} and late == [],
        do: %{state | load: Enum.into(grown, state.load)},
        else: state

    tests =
      running
      |> Map.values()
      |> Enum.concat(started)
      |> Enum.uniq()
      |> Enum.reduce(state.tests, fn file, acc ->
        Map.update(acc, file, MapSet.new(grown), &Enum.into(grown, &1))
      end)

    %{state | tests: tests}
  end

  defp apply_event(state, {:module_started, name, file}),
    do: %{state | running: Map.put(state.running, name, file)}

  defp apply_event(state, {:module_finished, name, _file}),
    do: %{state | running: Map.delete(state.running, name)}

  defp apply_event(state, :suite_finished), do: %{state | running: %{}}

  @doc """
  Writes `map` for `commit` under `refs/gatehouse/coverage` in the repository at `root`: a
  parentless commit whose tree holds only `map.etf`, so the ref keeps one
  map and no history.
  """
  @spec publish(Path.t(), String.t(), map()) :: String.t()
  def publish(root, commit, map) do
    map =
      map
      |> Map.take([:tests, :load])
      |> Map.merge(%{commit: commit, version: @version})

    tmp = Path.join(git_dir(root), "gatehouse-coverage-#{System.unique_integer([:positive])}")

    try do
      File.write!(tmp <> ".etf", :erlang.term_to_binary(map, [:compressed]))
      blob = git!(root, ["hash-object", "-w", tmp <> ".etf"])
      env = [{"GIT_INDEX_FILE", tmp <> ".index"}]
      git!(root, ["update-index", "--add", "--cacheinfo", "100644,#{blob},map.etf"], env)
      tree = git!(root, ["write-tree"], env)
      message = "coverage of #{commit}\n\nCoverage-Version: #{@version}\n"
      sha = git!(root, ["commit-tree", tree, "-m", message], @identity)
      git!(root, ["update-ref", @ref, sha])
      sha
    after
      File.rm(tmp <> ".etf")
      File.rm(tmp <> ".index")
    end
  end

  @doc "Reads the map under `refs/gatehouse/coverage`, or names why it cannot."
  @spec read(Path.t()) :: {:ok, map()} | {:error, String.t()}
  def read(root) do
    with {:ok, blob} <- blob(root),
         {:ok, map} <- decode(blob) do
      check_version(map)
    end
  end

  defp blob(root) do
    case System.cmd("git", ["cat-file", "blob", @ref <> ":map.etf"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {blob, 0} -> {:ok, blob}
      _ -> {:error, "no map at #{@ref}"}
    end
  end

  defp decode(blob) do
    {:ok, :erlang.binary_to_term(blob, [:safe])}
  rescue
    ArgumentError -> {:error, "map at #{@ref} is unreadable"}
  end

  defp check_version(%{version: @version, commit: commit} = map) when is_binary(commit),
    do: {:ok, map}

  defp check_version(%{version: other}),
    do: {:error, "map version #{inspect(other)}, reader #{@version}"}

  defp check_version(_), do: {:error, "map at #{@ref} is unreadable"}

  defp git_dir(root) do
    dir = git!(root, ["rev-parse", "--git-dir"])
    Path.expand(dir, root)
  end

  defp git!(root, args, env \\ []) do
    case System.cmd("git", args, cd: root, env: env, stderr_to_stdout: true) do
      {out, 0} ->
        String.trim(out)

      {out, status} ->
        raise Mix.Error, message: "git #{Enum.join(args, " ")} exited #{status}: #{out}"
    end
  end
end
