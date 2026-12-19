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
  moves one, is no rewrite. An existing test file whose diff only adds lines keying a
  test by a `tests: [key_tags:]` or `scenario_tags:` tag, with a string or a
  list of strings, is no rewrite either. A test whose header moves to another file takes
  its assertions with it, and a deleted test file whose scenario keys another
  test file holds is no weakening (`verification/FR-1427`). An agent's finding blocks; anyone else's is
  reported (`Gatehouse.Actor`).

  A test file whose last commit between the base and HEAD that touched it
  is a person's (`Gatehouse.Base.person_commit/3`) is measured from that
  commit, for both checks, and the step names the commit
  (`verification/FR-1302`).

  A finding on a test file an instruction commit covers
  (`Gatehouse.Base.instruction/3`) is reported, not blocking, and the step
  names the instruction: the orchestrator acts in the person's name on
  their recorded words.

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
        blocking = if actor == :agent, do: Enum.reject(found, & &1.report), else: found
        Actor.outcome("test_integrity", Enum.map(blocking, &"#{&1.file}: #{&1.message}"), actor)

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
         tests = Enum.reject(tests, &incoming?(root, &1)),
         kits = Enum.filter(changes, &kit?(&1, config)),
         {:ok, origins} <- origins(root, base, changes, {tests, kits}, code(config)),
         {:ok, lines, facts} <- assertion_lines(root, origins, assertions(config)) do
      {lines, moved} = moves(lines)
      {lines, moved} = moves_by_test(lines, moved, facts)
      {dropped, kept_notes} = held_elsewhere(root, changes, facts, config)
      keys = keys(root)

      found =
        for origin <- origins,
            origin = %{origin | tests: Enum.reject(origin.tests, &(elem(&1, 1) in dropped))},
            finding <-
              weakened(origin, lines) ++ rewritten(origin, lines, moved, code(config), keys),
            do: finding

      notes = for(%{note: note} <- origins, note != [], do: note) ++ kept_notes
      {found, instructed} = instructed(root, base, found, report?)
      {:ok, found, List.flatten(notes) ++ instructed}
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  defp instructed(root, base, found, report?) do
    Enum.map_reduce(found, [], fn finding, notes ->
      case Base.instruction(root, base, finding.file) do
        nil ->
          {Map.put(finding, :report, report?), notes}

        {sha, person, words} ->
          note =
            "test_integrity: #{finding.file}: under instruction #{String.slice(sha, 0, 9)} " <>
              "(#{person}: \"#{words}\"): #{finding.message}"

          {Map.put(finding, :report, true), [note | notes]}
      end
    end)
  end

  # During a merge, a test file the merge leaves as `MERGE_HEAD` has it came
  # through that side, which its own gate measured.
  defp incoming?(root, {_kind, path}) do
    blob(root, "MERGE_HEAD") != nil and
      blob(root, "MERGE_HEAD:./" <> path) == worktree_blob(root, path)
  end

  defp blob(root, rev) do
    case git(root, ["rev-parse", "-q", "--verify", rev]) do
      {sha, 0} -> String.trim(sha)
      _missing -> nil
    end
  end

  defp worktree_blob(root, path) do
    if File.regular?(Path.join(root, path)),
      do: root |> git(["hash-object", path]) |> elem(0) |> String.trim()
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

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

  # A test whose header line left one file and was added to another took its
  # assertions with it: the removed assertion lines the first file still has
  # are paid by as many added lines of the second that no removed line paid.
  defp moves_by_test(lines, moved, facts) do
    paths = lines |> Map.keys() |> Enum.sort()

    Enum.reduce(paths, {lines, moved}, fn from, {lines, moved} ->
      Enum.reduce(paths, {lines, moved}, fn to, {lines, moved} ->
        {removed, _} = lines[from]
        {_, added} = lines[to]
        names = MapSet.intersection(names(facts, from, :removed), names(facts, to, :added))

        take = min(length(removed), length(added))

        if from != to and take > 0 and MapSet.size(names) > 0 do
          lines =
            lines
            |> Map.update!(from, fn {r, a} -> {Enum.drop(r, take), a} end)
            |> Map.update!(to, fn {r, a} -> {r, Enum.drop(a, take)} end)

          {lines, moved |> MapSet.put(from) |> MapSet.put(to)}
        else
          {lines, moved}
        end
      end)
    end)
  end

  defp names(facts, path, side),
    do: facts |> Map.get(path, %{}) |> Map.get(side, []) |> MapSet.new()

  # A deleted test file whose every `@tag subject:` or `@tag scenario:` key
  # another test file still holds after the diff loses nothing the tree
  # proves (`verification/FR-1002`).
  defp held_elsewhere(root, changes, facts, config) do
    deleted = for {:deleted, path} <- changes, test?({:deleted, path}, config), do: path

    case deleted do
      [] ->
        {[], []}

      _ ->
        held = held_keys(root, deleted, config)

        Enum.reduce(deleted, {[], []}, fn path, {dropped, notes} ->
          keys = facts |> Map.get(path, %{}) |> Map.get(:keys, []) |> Enum.uniq()
          homes = Enum.map(keys, &Map.get(held, &1))

          if keys != [] and Enum.all?(homes, & &1) do
            files = homes |> Enum.uniq() |> Enum.join(", ")

            note =
              "test_integrity: #{path}: deleted; every scenario it held is still held by #{files}"

            {[path | dropped], [note | notes]}
          else
            {dropped, notes}
          end
        end)
    end
  end

  defp held_keys(root, deleted, config) do
    case System.cmd("git", ["ls-files", "--cached", "--others", "--exclude-standard"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        for path <- String.split(out, "\n", trim: true),
            path not in deleted,
            test?({:modified, path}, config),
            File.regular?(Path.join(root, path)),
            key <- tag_keys(File.read!(Path.join(root, path))),
            reduce: %{} do
          acc -> Map.put_new(acc, key, path)
        end

      _ ->
        %{}
    end
  end

  @tag_key ~r/@tag\s+(?:subject|scenario):\s*"([^"]+)"/

  defp tag_keys(text), do: for([_, key] <- Regex.scan(@tag_key, text), do: key)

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
              "restore them, or record a person's word with `mix gatehouse.instruct`"
        }
  end

  defp rewritten(
         %{tests: tests, implementation?: implementation?} = origin,
         lines,
         moved,
         code,
         keys
       ) do
    if implementation? do
      []
    else
      for {kind, path} <- tests,
          kind in [:modified, :deleted],
          not moved?(path, lines, moved),
          not (kind == :modified and keyed_only?(origin.diff, path, keys)),
          do: %{
            file: path,
            line: nil,
            message:
              "an existing test changed while #{no_code(code)}; " <>
                "change the code it covers with it, or record a person's word with `mix gatehouse.instruct`"
          }
    end
  end

  defp moved?(path, lines, moved),
    do: MapSet.member?(moved, path) and elem(Map.get(lines, path, {[], []}), 0) == []

  defp keys(root) do
    settings = Gatehouse.Tests.Settings.get(root)
    Enum.map(Enum.uniq(settings.key_tags ++ settings.scenario_tags), &to_string/1)
  end

  defp keyed_only?(diff, path, keys) do
    case diff.([path]) do
      {:ok, text} ->
        changed =
          text
          |> String.split("\n")
          |> Enum.drop_while(&(not String.starts_with?(&1, "@@")))
          |> Enum.filter(&String.match?(&1, ~r/^[+-]/))

        changed != [] and Enum.all?(changed, &key_line?(&1, keys))

      _error ->
        false
    end
  end

  @key_line ~r/^\+\s*@(?:tag|moduletag|describetag)\s+\(?\s*(\w+):\s*(?:"[^"]*"|\[\s*"[^"]*"(?:\s*,\s*"[^"]*")*\s*\])\s*\)?\s*$/

  defp key_line?(line, keys) do
    case Regex.run(@key_line, line) do
      [_, key] -> key in keys
      nil -> String.trim(line) == "+"
    end
  end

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
    Enum.reduce_while(origins, {:ok, %{}, %{}}, fn origin, {:ok, acc, facts} ->
      case origin_lines(root, origin, pattern) do
        {:ok, lines, more} -> {:cont, {:ok, Map.merge(acc, lines), Map.merge(facts, more)}}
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

      untracked_facts =
        for path <- new, not Map.has_key?(counted, path), into: %{} do
          text = File.read!(Path.join(root, path))
          {path, %{added: test_names(String.split(text, "\n"))}}
        end

      lines =
        counted
        |> Map.merge(untracked)
        |> Map.new(fn {path, {removed, added}} ->
          if path in kit_paths, do: {path, {[], added}}, else: {path, {removed, added}}
        end)

      {:ok, lines, Map.merge(diff_facts(diff), untracked_facts)}
    end
  end

  defp added(kits), do: for({kind, path} <- kits, kind != :deleted, do: {kind, path})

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

  @test_header ~r/^\s*test\s+"([^"]+)"/

  defp test_names(lines),
    do: for(line <- lines, [_, name] <- [Regex.run(@test_header, line)], do: name)

  # Per file of the diff: the `test "name"` headers and the `@tag` keys on
  # each side.
  defp diff_facts(diff) do
    {facts, _file} =
      diff
      |> String.split("\n")
      |> Enum.reduce({%{}, nil}, fn line, {facts, file} ->
        cond do
          String.starts_with?(line, "diff --git ") ->
            {facts, header_path(line)}

          file != nil and String.starts_with?(line, "-") ->
            text = String.slice(line, 1..-1//1)
            {fact(facts, file, :removed, test_names([text]), tag_keys(text)), file}

          file != nil and String.starts_with?(line, "+") ->
            {fact(facts, file, :added, test_names([String.slice(line, 1..-1//1)]), []), file}

          true ->
            {facts, file}
        end
      end)

    facts
  end

  defp fact(facts, _file, _side, [], []), do: facts

  defp fact(facts, file, side, names, keys) do
    Map.update(facts, file, %{side => names, keys: keys}, fn entry ->
      entry
      |> Map.update(side, names, &(names ++ &1))
      |> Map.update(:keys, keys, &(keys ++ &1))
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
