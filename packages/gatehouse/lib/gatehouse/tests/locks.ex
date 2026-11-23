defmodule Gatehouse.Tests.Locks do
  @moduledoc """
  What a changed `mix.lock` selects (`testing/FR-1494`): each changed git
  entry whose two revisions its checkout under `deps/` holds names the
  modules of the `.ex` files the range changed; a Hex entry, an added or
  removed one, or a revision the checkout lacks selects every test of each
  app whose `mix.exs` reaches the dependency.
  """

  alias Gatehouse.RawFile
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Settings

  @git_env Enum.map(~w(GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR), &{&1, nil})

  @doc """
  `{named, selected}` for the changed `locks` of `graph` since `base`:
  `named` as `[{cause, modules}]` for the files naming one of `modules`,
  `selected` as `[{test, cause}]`. With no `base` or an unreadable lock,
  every test is selected.
  """
  def seeds(_graph, [], _base), do: {[], []}

  def seeds(graph, locks, nil),
    do: {[], for(lock <- locks, test <- graph.tests, do: {test, lock})}

  def seeds(graph, locks, base) do
    locks
    |> Enum.map(&lock_seeds(graph, &1, base))
    |> Enum.reduce({[], []}, fn {named, selected}, {n, s} -> {n ++ named, s ++ selected} end)
  end

  defp lock_seeds(graph, lock, base) do
    with {:ok, old} <- parse(git(graph.root, ["show", "#{base}:#{lock}"])),
         {:ok, new} <- parse(RawFile.read(Path.join(graph.root, lock))) do
      deps_dir = Path.join([graph.root, Path.dirname(lock), "deps"])

      changed =
        (Map.keys(old) ++ Map.keys(new))
        |> Enum.uniq()
        |> Enum.filter(&(old[&1] != new[&1]))
        |> Enum.sort()

      Enum.reduce(changed, {[], []}, fn dep, {named, selected} ->
        case modules(Path.join(deps_dir, to_string(dep)), old[dep], new[dep]) do
          {:ok, files} ->
            {named ++ for({file, mods} <- files, do: {"#{lock} #{dep}: #{file}", mods}), selected}

          {:wide, reason} ->
            cause = "#{lock} #{dep}: #{reason}"
            {named, selected ++ for(test <- dependents(graph, new, dep), do: {test, cause})}
        end
      end)
    else
      _unreadable -> {[], for(test <- graph.tests, do: {test, lock})}
    end
  end

  defp parse({:ok, source}), do: parse({source, 0})
  defp parse({:error, :enoent}), do: {:ok, %{}}

  defp parse({source, 0}) when is_binary(source) do
    with {:ok, quoted} <- Code.string_to_quoted(source, emit_warnings: false),
         {map, _binding} when is_map(map) <- Code.eval_quoted(quoted) do
      {:ok, map}
    else
      _ -> :error
    end
  rescue
    _ -> :error
  end

  defp parse({missing, status}) when is_binary(missing) and is_integer(status), do: {:ok, %{}}
  defp parse(_unreadable), do: :error

  defp modules(dir, {:git, _url, old, _old_opts}, {:git, _, new, new_opts}) do
    under = List.wrap(new_opts[:subdir])

    case git(dir, ["diff", "--name-only", "--no-renames", old, new, "--" | under]) do
      {out, 0} ->
        files =
          for file <- String.split(out, "\n", trim: true),
              Path.extname(file) == ".ex",
              mods = defined(dir, old, file) ++ defined(dir, new, file),
              mods != [],
              do: {file, Enum.uniq(mods)}

        {:ok, files}

      _ ->
        {:wide, "revision unreadable"}
    end
  end

  defp modules(_dir, old, new) when elem(old, 0) == :hex or elem(new, 0) == :hex,
    do: {:wide, "hex"}

  defp modules(_dir, nil, _new), do: {:wide, "added"}
  defp modules(_dir, _old, nil), do: {:wide, "removed"}
  defp modules(_dir, _old, _new), do: {:wide, "changed"}

  defp defined(dir, rev, file) do
    case git(dir, ["show", "#{rev}:#{file}"]) do
      {source, 0} -> Closure.defined(source)
      _ -> []
    end
  end

  # The tests of each app whose `mix.exs` names, directly or through a
  # sibling app, a lock entry or a git checkout, the dependency `dep`.
  defp dependents(graph, lock, dep) do
    s = graph.settings
    apps = graph.tests |> Enum.map(&Settings.app_dir(s, &1)) |> Enum.uniq()
    named = Map.new(apps, &{&1, names(graph.root, Settings.in_app(&1, "mix.exs"))})
    siblings = for {app, names} <- named, app != "", do: {Path.basename(app), names}

    requires =
      Map.new(lock, fn {name, entry} -> {to_string(name), requires(graph.root, name, entry)} end)
      |> Map.merge(Map.new(siblings), fn _name, a, b -> a ++ b end)

    reaching = reaching(requires, MapSet.new([to_string(dep)]))

    hit =
      for {app, names} <- named,
          names == :unreadable or Enum.any?(names, &MapSet.member?(reaching, &1)),
          into: MapSet.new(),
          do: app

    Enum.filter(graph.tests, &MapSet.member?(hit, Settings.app_dir(s, &1)))
  end

  defp reaching(requires, seen) do
    more =
      for {name, needs} <- requires,
          not MapSet.member?(seen, name),
          is_list(needs),
          Enum.any?(needs, &MapSet.member?(seen, &1)),
          into: MapSet.new(),
          do: name

    if Enum.empty?(more), do: seen, else: reaching(requires, MapSet.union(seen, more))
  end

  defp requires(_root, _name, entry) when elem(entry, 0) == :hex and tuple_size(entry) > 5,
    do: for({dep, _req, _opts} <- elem(entry, 5), do: to_string(dep))

  defp requires(root, name, _entry) do
    case names(root, Path.join(["deps", to_string(name), "mix.exs"])) do
      :unreadable -> []
      names -> names
    end
  end

  defp names(root, mix_exs) do
    case RawFile.read(Path.join(root, mix_exs)) do
      {:ok, body} ->
        tuples = Regex.scan(~r/\{\s*:(\w+)\s*,/, body, capture: :all_but_first)
        paths = Regex.scan(~r{deps/(\w+)}, body, capture: :all_but_first)
        tuples |> Kernel.++(paths) |> List.flatten() |> Enum.uniq()

      {:error, _} ->
        :unreadable
    end
  end

  defp git(dir, args) do
    if RawFile.exists?(Path.join(dir, ".git")),
      do:
        System.cmd(RawFile.executable("git"), args,
          cd: dir,
          env: @git_env,
          stderr_to_stdout: true
        ),
      else: {"", 1}
  end
end
