defmodule Gatehouse.SourceRules.TestIntegrity do
  @moduledoc """
  A diff that weakens its tests (`verification/FR-1002`). Against the base
  ref (`Gatehouse.Base`), a test file that loses more lines matching the
  assertion pattern than it gains is a finding naming both counts, and so
  is an existing test file changed while no implementation file changes,
  meaning a file under a `lib/` directory, under the repository's
  `.githooks/` directory, or under a `priv/` directory outside its `test*`
  and `fixtures` entries. A new test file is never a rewrite. An assertion
  line removed from one test file that another test file of the diff adds
  unchanged, whitespace aside, is moved: it counts on neither side, and an
  existing test file whose only removed assertion lines are moved, and that
  moves one, is no rewrite. An agent's finding blocks; anyone else's is
  reported (`Gatehouse.Actor`).

  A test file whose last commit between the base and HEAD that touched it
  is a person's (`Gatehouse.Base.person_commit/3`) is measured from that
  commit, for both checks, and the step names the commit
  (`verification/FR-1302`).

  A line counts once however many  assertions it holds, and an assertion
  folded into a helper is not counted. `source_rules:` in `.gatehouse.exs`
  names the `tests:` globs, else `**/test/**/*_test.exs`, and
  `integrity: [assertions: regex]`, else the ExUnit family, and
  `integrity: [code: globs]` naming the implementation files
  (`verification/FR-1303`), else the rule above. The finding names the globs
  it read. `integrity: [kits: globs]` names test kit files: an assertion line
  a test file loses and a kit file of the diff adds is moved too
  (`verification/FR-1401`), and a kit file is never judged itself.

  As a `Gatehouse.SourceRules` module it finds nothing on the base; the
  `:test_integrity` step runs it alone and ends `skipped` there.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.SourceRules

  alias Gatehouse.{Actor, Base, Config}

  @assertions ~r/\b(?:assert|refute)(?:_[a-z_]+)?\b|\bflunk\b|\bcatch_(?:error|exit|throw)\b/
  @tests ["**/test/**/*_test.exs"]

  @impl true
  def rules do
    [
      Gatehouse.SourceRules.rule("test_integrity", fn root ->
        case findings(root, config: Gatehouse.SourceRules.config()) do
          {:ok, found, _notes} -> found
          {:skipped, _reason} -> []
          {:error, message} -> [%{file: "", line: nil, message: message}]
        end
      end)
    ]
  end

  @doc """
  The number of lines of `text` that hold an assertion: `assertions:` of `integrity:` in `config`
  (the `source_rules:` section), else the ExUnit family. A line counts once however many
  assertions it holds (`verification/FR-1002`).
  """
  @spec count(String.t(), keyword()) :: non_neg_integer()
  def count(text, config \\ []) do
    pattern = assertions(config)
    text |> String.split("\n") |> Enum.count(&Regex.match?(pattern, &1))
  end

  @doc """
  The step's outcome over `root`: `{:skipped, reason}` on the base, else
  `Gatehouse.Actor.outcome/3` over the findings. `actor:`, `base:` and
  `config:` (the `source_rules:` section) default to the environment, the
  resolved base and `root`'s `.gatehouse.exs`.
  """
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()} | {:warned | :skipped, String.t()}
  def run(root \\ Config.root(), opts \\ []) do
    actor = Keyword.get_lazy(opts, :actor, &Actor.current/0)

    case findings(root, Keyword.put(opts, :actor, actor)) do
      {:ok, found, notes} ->
        Enum.each(notes, fn note -> Mix.shell().info(note) end)
        Actor.outcome("test_integrity", Enum.map(found, &"#{&1.file}: #{&1.message}"), actor)

      other ->
        other
    end
  end

  # `{:ok, findings, notes}` over the diff against the base, each finding
  # marked `report: true` unless the actor is an agent. A test file whose
  # last commit on the lane is a person's is measured from that commit
  # (`verification/FR-1302`), and a note names it.
  defp findings(root, opts) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)
    report? = Keyword.get_lazy(opts, :actor, &Actor.current/0) != :agent
    config = Keyword.get_lazy(opts, :config, fn -> Config.section(:source_rules, root) end)

    with nil <- Base.skip(root, base),
         {:ok, changes} <- Base.changes(root, base),
         tests = Enum.filter(changes, &test?(&1, config)),
         kits = Enum.filter(changes, &kit?(&1, config)),
         {:ok, origins} <- origins(root, base, changes, {tests, kits}, code(config)),
         {:ok, lines} <- assertion_lines(root, origins, assertions(config)) do
      {lines, moved} = moves(lines)

      found =
        for origin <- origins,
            finding <-
              weakened(origin, lines) ++ rewritten(origin, lines, moved, code(config)),
            do: finding

      notes = for %{note: note} <- origins, note != [], do: note
      {:ok, Enum.map(found, &Map.put(&1, :report, report?)), List.flatten(notes)}
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  defp test?({_kind, path}, config),
    do: Gatehouse.Glob.match?(Keyword.get(config, :tests, @tests), path)

  defp kit?({_kind, path}, config) do
    case get_in(config, [:integrity, :kits]) do
      nil -> false
      globs -> Gatehouse.Glob.match?(globs, path)
    end
  end

  defp assertions(config), do: get_in(config, [:integrity, :assertions]) || @assertions

  defp code(config), do: get_in(config, [:integrity, :code])

  # The baselines the tests are measured from: the base for a file no person
  # commit touched on the lane, else the file's last person commit.
  defp origins(root, base, changes, {tests, kits}, code) do
    owners = Map.new(tests, fn {_kind, path} -> {path, Base.person_commit(root, base, path)} end)
    {own, owned} = Enum.split_with(tests, fn {_kind, path} -> owners[path] == nil end)
    groups = Enum.group_by(owned, fn {_kind, path} -> owners[path] end)

    base_origin = %{
      tests: own,
      kits: kits,
      implementation?: Enum.any?(changes, fn {_kind, path} -> implementation?(path, code) end),
      diff: &Base.diff(root, base, &1),
      label: "the base",
      note: []
    }

    Enum.reduce_while(groups, {:ok, [base_origin]}, fn {{sha, person}, files}, {:ok, acc} ->
      paths = Enum.map(files, &elem(&1, 1))

      case Base.changes_since(root, sha) do
        {:ok, since} ->
          origin = %{
            tests: Enum.filter(since, fn {_kind, path} -> path in paths end),
            implementation?:
              Enum.any?(since, fn {_kind, path} -> implementation?(path, code) end),
            diff: &Base.diff_since(root, sha, &1),
            label: "person commit " <> String.slice(sha, 0, 9),
            note:
              for(
                path <- paths,
                do:
                  "test_integrity: #{path}: measured from person commit #{String.slice(sha, 0, 9)} (#{person})"
              )
          }

          {:cont, {:ok, acc ++ [origin]}}

        {:error, message} ->
          {:halt, {:error, message}}
      end
    end)
  end

  defp weakened(%{tests: tests, label: label}, lines) do
    for {_kind, path} <- tests,
        {removed, added} = Map.get(lines, path, {[], []}),
        {removed, added} = {length(removed), length(added)},
        removed > added,
        do: %{
          file: path,
          line: nil,
          message:
            "#{removed} assertion lines removed and #{added} added against #{label}; " <>
              "restore them, or have a person commit the rewrite"
        }
  end

  defp rewritten(%{tests: tests, implementation?: implementation?}, lines, moved, code) do
    if implementation? do
      []
    else
      for {kind, path} <- tests,
          kind in [:modified, :deleted],
          not moved?(path, lines, moved),
          do: %{
            file: path,
            line: nil,
            message:
              "an existing test changed while #{no_code(code)}; " <>
                "change the code it covers with it, or have a person commit it"
          }
    end
  end

  defp moved?(path, lines, moved),
    do: MapSet.member?(moved, path) and elem(Map.get(lines, path, {[], []}), 0) == []

  # Takes each removed line that another file adds out of both, and the set
  # of files a moved line left or reached.
  defp moves(lines) do
    paths = lines |> Map.keys() |> Enum.sort()

    Enum.reduce(paths, {lines, MapSet.new()}, fn from, {lines, moved} ->
      {removed, _added} = lines[from]

      {kept, lines, moved} =
        Enum.reduce(removed, {[], lines, moved}, fn line, {kept, lines, moved} ->
          case Enum.find(paths, &(&1 != from and line in elem(lines[&1], 1))) do
            nil ->
              {[line | kept], lines, moved}

            to ->
              lines = Map.update!(lines, to, fn {r, a} -> {r, List.delete(a, line)} end)
              {kept, lines, moved |> MapSet.put(from) |> MapSet.put(to)}
          end
        end)

      {Map.update!(lines, from, fn {_r, a} -> {Enum.reverse(kept), a} end), moved}
    end)
  end

  defp no_code(nil), do: "no file under lib/ or priv/ did (nor under the repository's .githooks/)"

  defp no_code(code),
    do: "no file matching #{Enum.map_join(List.wrap(code), ", ", &inspect/1)} did"

  defp implementation?(path, nil), do: implementation?(path)
  defp implementation?(path, code), do: Gatehouse.Glob.match?(code, path)

  defp implementation?(path) do
    dirs = path |> Path.split() |> Enum.drop(-1)
    name = Path.basename(path)

    "lib" in dirs or List.first(dirs) == ".githooks" or
      case Enum.drop_while(dirs, &(&1 != "priv")) do
        [] -> false
        [_priv | rest] -> not Enum.any?([name | rest], &support?/1)
      end
  end

  defp support?(entry), do: String.starts_with?(entry, "test") or entry in ["fixture", "fixtures"]

  defp assertion_lines(root, origins, pattern) do
    Enum.reduce_while(origins, {:ok, %{}}, fn origin, {:ok, acc} ->
      case origin_lines(root, origin, pattern) do
        {:ok, lines} -> {:cont, {:ok, Map.merge(acc, lines)}}
        error -> {:halt, error}
      end
    end)
  end

  defp origin_lines(root, %{tests: tests, diff: diff} = origin, pattern) do
    kits = Map.get(origin, :kits, [])

    {new, tracked} =
      Enum.split_with(tests ++ added(kits), fn {kind, _} -> kind == :added end)

    kit_paths = Enum.map(kits, &elem(&1, 1))
    new = Enum.map(new, &elem(&1, 1))
    tracked = Enum.map(tracked, &elem(&1, 1))

    with {:ok, diff} <- diff.(tracked ++ new) do
      counted = diff_lines(diff, pattern)

      untracked =
        for path <- new, not Map.has_key?(counted, path), into: %{} do
          text = File.read!(Path.join(root, path))
          {path, {[], matching(String.split(text, "\n"), pattern)}}
        end

      {:ok,
       counted
       |> Map.merge(untracked)
       |> Map.new(fn {path, {removed, added}} ->
         if path in kit_paths, do: {path, {[], added}}, else: {path, {removed, added}}
       end)}
    end
  end

  defp added(kits), do: for({kind, path} <- kits, kind != :deleted, do: {kind, path})

  # Per file of a zero-context `git diff`, `{removed, added}` lines matching
  # `pattern`, whitespace collapsed.
  defp diff_lines(diff, pattern) do
    {lines, _file, _in_hunk} =
      diff
      |> String.split("\n")
      |> Enum.reduce({%{}, nil, false}, fn line, {counts, file, in_hunk} ->
        cond do
          String.starts_with?(line, "diff --git ") ->
            {counts, header_path(line), false}

          String.starts_with?(line, "@@") ->
            {counts, file, true}

          in_hunk and String.starts_with?(line, "-") ->
            {bump(counts, file, line, pattern, 0), file, true}

          in_hunk and String.starts_with?(line, "+") ->
            {bump(counts, file, line, pattern, 1), file, true}

          true ->
            {counts, file, in_hunk}
        end
      end)

    Map.new(lines, fn {file, {removed, added}} ->
      {file, {Enum.reverse(removed), Enum.reverse(added)}}
    end)
  end

  defp header_path(line) do
    [_, path] = Regex.run(~r/^diff --git a\/.* b\/(.*)$/, line)
    path
  end

  defp bump(counts, file, line, pattern, index) do
    text = String.slice(line, 1..-1//1)

    if Regex.match?(pattern, text),
      do:
        Map.update(counts, file, put_elem({[], []}, index, [normal(text)]), fn sides ->
          put_elem(sides, index, [normal(text) | elem(sides, index)])
        end),
      else: Map.put_new(counts, file, {[], []})
  end

  defp matching(lines, pattern),
    do: for(line <- lines, Regex.match?(pattern, line), do: normal(line))

  defp normal(line), do: line |> String.split() |> Enum.join(" ")
end
