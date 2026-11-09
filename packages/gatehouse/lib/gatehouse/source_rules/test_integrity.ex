defmodule Gatehouse.SourceRules.TestIntegrity do
  @moduledoc """
  A diff that weakens its tests (`verification/FR-1002`). Against the base
  ref (`Gatehouse.Base`), a test file that loses more lines matching the
  assertion pattern than it gains is a finding naming both counts, and so
  is an existing test file changed while no implementation file changes,
  meaning a file under a `lib/` directory, under the repository's
  `.githooks/` directory, or under a `priv/` directory outside its `test*`
  and `fixtures` entries. A new test file is never a rewrite. An agent's finding blocks;
  anyone else's is reported (`Gatehouse.Actor`).

  A line counts once however many assertions it holds, and an assertion
  folded into a helper is not counted. `source_rules:` in `.gatehouse.exs`
  names the `tests:` globs, else `**/test/**/*_test.exs`, and
  `integrity: [assertions: regex]`, else the ExUnit family.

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
          {:ok, found} -> found
          {:skipped, _reason} -> []
          {:error, message} -> [%{file: "", line: nil, message: message}]
        end
      end)
    ]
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
      {:ok, found} ->
        Actor.outcome("test_integrity", Enum.map(found, &"#{&1.file}: #{&1.message}"), actor)

      other ->
        other
    end
  end

  # `{:ok, findings}` over the diff against the base, each marked
  # `report: true` unless the actor is an agent.
  defp findings(root, opts) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)
    report? = Keyword.get_lazy(opts, :actor, &Actor.current/0) != :agent
    config = Keyword.get_lazy(opts, :config, fn -> Config.section(:source_rules, root) end)

    with nil <- Base.skip(root, base),
         {:ok, changes} <- Base.changes(root, base),
         tests = Enum.filter(changes, &test?(&1, config)),
         {:ok, counts} <- counts(root, base, tests, assertions(config)) do
      found = weakened(tests, counts) ++ rewritten(tests, changes)
      {:ok, Enum.map(found, &Map.put(&1, :report, report?))}
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  defp test?({_kind, path}, config),
    do: Gatehouse.Glob.match?(Keyword.get(config, :tests, @tests), path)

  defp assertions(config), do: get_in(config, [:integrity, :assertions]) || @assertions

  defp weakened(tests, counts) do
    for {_kind, path} <- tests,
        {removed, added} = Map.get(counts, path, {0, 0}),
        removed > added,
        do: %{
          file: path,
          line: nil,
          message:
            "#{removed} assertion lines removed and #{added} added against the base; " <>
              "restore them, or have a person commit the rewrite"
        }
  end

  defp rewritten(tests, changes) do
    if Enum.any?(changes, fn {_kind, path} -> implementation?(path) end) do
      []
    else
      for {kind, path} <- tests,
          kind in [:modified, :deleted],
          do: %{
            file: path,
            line: nil,
            message:
              "an existing test changed while no file under lib/ or priv/ did; " <>
                "change the code it covers with it, or have a person commit it"
          }
    end
  end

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

  defp counts(root, base, tests, pattern) do
    {new, tracked} = Enum.split_with(tests, fn {kind, _} -> kind == :added end)
    new = Enum.map(new, &elem(&1, 1))
    tracked = Enum.map(tracked, &elem(&1, 1))

    with {:ok, diff} <- Base.diff(root, base, tracked ++ new) do
      counted = count_diff(diff, pattern)

      untracked =
        for path <- new, not Map.has_key?(counted, path), into: %{} do
          text = File.read!(Path.join(root, path))
          {path, {0, matching(String.split(text, "\n"), pattern)}}
        end

      {:ok, Map.merge(counted, untracked)}
    end
  end

  # Per file of a zero-context `git diff`, `{removed, added}` lines matching `pattern`.
  defp count_diff(diff, pattern) do
    {counts, _file, _in_hunk} =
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

    counts
  end

  defp header_path(line) do
    [_, path] = Regex.run(~r/^diff --git a\/.* b\/(.*)$/, line)
    path
  end

  defp bump(counts, file, line, pattern, index) do
    if Regex.match?(pattern, String.slice(line, 1..-1//1)) do
      Map.update(
        counts,
        file,
        put_elem({0, 0}, index, 1),
        &put_elem(&1, index, elem(&1, index) + 1)
      )
    else
      Map.put_new(counts, file, {0, 0})
    end
  end

  defp matching(lines, pattern), do: Enum.count(lines, &Regex.match?(pattern, &1))
end
