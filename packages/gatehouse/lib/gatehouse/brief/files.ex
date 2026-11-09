defmodule Gatehouse.Brief.Files do
  @moduledoc """
  The files and tests of one context for `Gatehouse.Brief`: its lib and
  test trees, the promoted tests naming its modules, and the command that
  runs them.
  """
  @moduledoc tier: :internal

  @doc "The files of `context` under the settings' root: its lib and test trees."
  @spec files(keyword(), String.t(), [String.t()]) :: [String.t()]
  def files(settings, context, names) do
    root = settings[:root]

    if context == inspect(settings[:namespace]),
      do: namespace_files(root, settings, names),
      else: context_files(root, settings, Macro.underscore(context))
  end

  defp namespace_files(root, settings, names) do
    dirs = Enum.map(names, &Macro.underscore/1)

    lib =
      for {app, lib} <- settings[:trees],
          path <- Path.wildcard(Path.join([root, lib, "*.ex"])),
          Path.basename(path, ".ex") not in dirs,
          do: {app, Path.relative_to(path, root)}

    tests =
      for {app, path} <- lib,
          test = Path.join([app, settings[:tests], Path.basename(path, ".ex") <> "_test.exs"]),
          File.exists?(Path.join(root, test)),
          do: test

    Enum.map(lib, &elem(&1, 1)) ++ tests
  end

  defp context_files(root, settings, dir) do
    settings[:trees]
    |> Enum.flat_map(fn {app, lib} ->
      tests = Path.join(app, settings[:tests])

      [Path.join(lib, dir), Path.join(tests, dir)]
      |> Enum.flat_map(&Path.wildcard(Path.join([root, &1, "**/*.{ex,exs}"])))
      |> Enum.concat(Path.wildcard(Path.join([root, lib, dir <> ".ex"])))
      |> Enum.concat(Path.wildcard(Path.join([root, tests, dir <> "_test.exs"])))
    end)
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.sort()
  end

  @doc false
  @spec promoted_tests(keyword(), String.t()) :: [String.t()]
  def promoted_tests(settings, context) do
    root = settings[:root]
    namespace = inspect(settings[:namespace])
    openspec = Keyword.get(settings[:config] || [], :openspec, [])[:root] || "openspec"
    module = ~r/(?<![\w.])#{Regex.escape(namespace <> "." <> context)}(?![\w])/

    rows =
      case File.read(Path.join([root, openspec, "promoted.tsv"])) do
        {:ok, text} when context != namespace -> String.split(text, "\n", trim: true)
        _none -> []
      end

    Enum.sort(
      for row <- rows,
          not String.starts_with?(row, "#"),
          [_change, _test, live | _] <- [String.split(row, "\t")],
          {:ok, source} <- [File.read(Path.join(root, live))],
          Regex.match?(module, source),
          uniq: true,
          do: live
    )
  end

  @doc false
  def test_command(files, promoted, settings) do
    tests = settings[:tests]

    own =
      for {app, _lib} <- settings[:trees],
          file <- files,
          String.starts_with?(file, Path.join(app, tests) <> "/"),
          do: {app, test_target(String.replace_prefix(file, app <> "/", ""), tests)}

    carried =
      for path <- promoted,
          [app, rel] <- [String.split(path, "/test/", parts: 2)],
          do: {app, Path.join("test", rel)}

    targets = Enum.uniq(own ++ carried)

    commands =
      for app <- targets |> Enum.map(&elem(&1, 0)) |> Enum.uniq(),
          do: "(cd #{app} && mix test " <> Enum.join(for({^app, t} <- targets, do: t), " ") <> ")"

    if commands != [], do: Enum.join(commands, "; ")
  end

  defp test_target(path, tests) do
    case path |> String.replace_prefix(tests <> "/", "") |> Path.split() do
      [_file] -> path
      [dir | _] -> Path.join(tests, dir)
    end
  end
end
