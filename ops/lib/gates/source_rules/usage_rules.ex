defmodule Ops.Gates.SourceRules.UsageRules do
  @moduledoc """
  Every framework package ships its usage rules, and every Spark DSL its
  `spark.cheat_sheets` alias (`testing/FR-294`). Every public kit function is
  named in its own package's usage rules (`testing/FR-1567`): each `fun` and
  `macro` row of a `test_kit.snapshot`, and of the test kit's `api.snapshot`
  where the module is on `LagrangeTestKit.surface/0` or of `tier: :public`.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [rule: 2, files: 2, lines: 4, code: 1, text: 1]

  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface

  @test_kit "packages/lagrange_test_kit"
  @row ~r{^(?:fun|macro) (.+)\.([^./]+)/(\d+)$}

  @impl true
  def rules,
    do: [
      rule("package_usage_rules", &usage_rules/1),
      rule("dsl_cheat_sheets", &cheat_sheets/1),
      rule("kit_usage_rules", &kit_usage_rules/1)
    ]

  defp kit_usage_rules(root) do
    for {snapshot, read?} <- kit_snapshots(root),
        package = Path.dirname(snapshot),
        rules = rule_lines(root, package),
        {line, module, name, arity} <- snapshot_rows(root, snapshot),
        read?.(module),
        not named?(rules, module, name),
        do: %{
          file: snapshot,
          line: line,
          message:
            "#{package}: #{module}.#{name}/#{arity} is a public kit function no usage rule of the package names; " <>
              "name it in #{package}/usage-rules.md (`testing/FR-1567`)"
        }
  end

  defp kit_snapshots(root) do
    kits = for snapshot <- files(root, "packages/*/test_kit.snapshot"), do: {snapshot, &all/1}
    api = Path.join(@test_kit, "api.snapshot")

    if File.regular?(Path.join(root, api)),
      do: kits ++ [{api, test_kit_surface(root)}],
      else: kits
  end

  defp all(_module), do: true

  defp test_kit_surface(root) do
    kit = Path.join(root, @test_kit)
    source = Path.join(kit, "lib/lagrange_test_kit.ex")
    surface = if File.regular?(source), do: Ops.KitSurface.surface_modules(source), else: []

    tiers =
      kit
      |> PackageSurface.files("lib")
      |> Enum.map(&References.tiers/1)
      |> Enum.reduce(%{}, &Map.merge/2)

    readable = MapSet.new(surface ++ for({module, :public} <- tiers, do: module), &inspect/1)
    &MapSet.member?(readable, &1)
  end

  defp snapshot_rows(root, snapshot) do
    root
    |> Path.join(snapshot)
    |> File.read!()
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {text, line} ->
      case Regex.run(@row, text, capture: :all_but_first) do
        [module, name, arity] -> [{line, module, name, arity}]
        nil -> []
      end
    end)
  end

  defp rule_lines(root, package) do
    for file <-
          files(root, [
            Path.join(package, "usage-rules.md"),
            Path.join(package, "usage-rules/*.md")
          ]),
        line <- String.split(File.read!(Path.join(root, file)), "\n"),
        do: line
  end

  # `Module.function`, `Last.function`, or the function beside the module
  # (its full name or last segment) in one rule line.
  defp named?(rules, module, name) do
    last = module |> String.split(".") |> List.last()
    fun = Regex.escape(name)
    tail = "(?![\\w?!])"

    qualified =
      Regex.compile!(
        "(?<![\\w])(?:#{Regex.escape(module)}|#{Regex.escape(last)})\\.#{fun}#{tail}"
      )

    word = Regex.compile!("(?<![\\w.])#{fun}#{tail}")

    names_module =
      Regex.compile!("(?<![\\w])(?:#{Regex.escape(module)}|#{Regex.escape(last)})(?![\\w])")

    Enum.any?(rules, fn line ->
      Regex.match?(qualified, line) or
        (Regex.match?(names_module, line) and Regex.match?(word, line))
    end)
  end

  defp usage_rules(root) do
    for lib <- files(root, "packages/*/lib"),
        package = Path.dirname(lib),
        not File.regular?(Path.join([root, package, "usage-rules.md"])),
        do: %{
          file: package,
          line: nil,
          message:
            "has a lib/ and no usage-rules.md; write what the package is for, its entry points and what not to call (`testing/FR-294`)"
        }
  end

  defp cheat_sheets(root) do
    for file <- files(root, "packages/*/lib/**/*.ex"),
        [line | _] <- [lines(root, file, :spark_extension, code(text("use Spark.Dsl.Extension")))],
        package = file |> Path.split() |> Enum.take(2) |> Path.join(),
        not cheat_sheets?(root, package),
        extension <- extensions(Path.join(root, file)),
        do: %{
          file: file,
          line: line,
          message:
            "#{package} defines the Spark extension #{extension} and its mix.exs has no `spark.cheat_sheets` alias (`testing/FR-294`)"
        }
  end

  defp cheat_sheets?(root, package) do
    case File.read(Path.join([root, package, "mix.exs"])) do
      {:ok, mix} -> String.contains?(mix, "spark.cheat_sheets")
      {:error, _} -> false
    end
  end

  defp extensions(path) do
    case Code.string_to_quoted(File.read!(path)) do
      {:ok, ast} -> walk(ast, [])
      {:error, _} -> []
    end
  end

  defp walk({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, outer) do
    name = outer ++ parts
    here = if Enum.any?(statements(body), &spark_use?/1), do: [Enum.join(name, ".")], else: []
    here ++ walk(body, name)
  end

  defp walk({_, _, args}, outer) when is_list(args), do: Enum.flat_map(args, &walk(&1, outer))
  defp walk(list, outer) when is_list(list), do: Enum.flat_map(list, &walk(&1, outer))
  defp walk({left, right}, outer), do: walk(left, outer) ++ walk(right, outer)
  defp walk(_node, _outer), do: []

  defp statements({:__block__, _, body}), do: body
  defp statements(body), do: [body]

  defp spark_use?({:use, _, [{:__aliases__, _, [:Spark, :Dsl, :Extension]} | _]}), do: true
  defp spark_use?(_node), do: false
end
