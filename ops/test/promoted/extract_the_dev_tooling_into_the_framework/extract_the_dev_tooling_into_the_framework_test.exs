defmodule Axonn.Promoted.ExtractTheDevToolingIntoTheFramework.GatePackageTest do
  @moduledoc """
  Promoted out of the archived change extract-the-dev-tooling-into-the-framework.

  `verification/FR-064` and `verification/FR-065`: the gate tools are the `gatehouse` package, configured per project and never loaded by path.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @package "packages/gatehouse"
  @gate Module.concat([Gatehouse, Gate])
  @step Module.concat([Gatehouse, Step])
  @ops_gates Module.concat([Ops, Gates])

  defp read(path), do: File.read!(Path.join(@root, path))

  defp tracked(globs) do
    {out, 0} = System.cmd("git", ["ls-files", "--" | globs], cd: @root)
    String.split(out, "\n", trim: true)
  end

  defp config, do: @root |> Path.join(".gatehouse.exs") |> Code.eval_file() |> elem(0)

  defp table_steps(gate) do
    [_, region] = String.split(read("docs/agents/gates.md"), "`mix #{gate}`:", parts: 2)
    [table | _] = String.split(region, ~r/\n`mix /, parts: 2)
    for [_, name] <- Regex.scan(~r/^\| `([^`]+)` \|/m, table), do: name
  end

  defp package_modules do
    app = :gatehouse
    Application.load(app)
    {:ok, modules} = :application.get_key(app, :modules)
    modules
  end

  @tag scenario: "verification/FR-064/S1"
  test "the package names no product and needs no dependency" do
    files = tracked(["#{@package}/lib", "#{@package}/mix.exs"])
    assert Enum.any?(files, &String.ends_with?(&1, ".ex")), "packages/gatehouse/lib is empty"

    for file <- files do
      refute read(file) =~ ~r/\b(?:Axonn|AxonnWeb)\b|\bOps\.|\b(?:apps|packages|ops)\//, file
    end

    mix = read("#{@package}/mix.exs")
    deps = Regex.scan(~r/\{:(\w+),/, mix |> String.split("defp deps", parts: 2) |> List.last())
    assert Enum.map(deps, &List.last/1) -- ["ex_doc"] == []
    assert mix =~ ~r/package:\s*\[/
    assert mix =~ ~r/files:\s*~w\([^)]*lib[^)]*mix\.exs[^)]*\)/
  end

  @tag scenario: "verification/FR-064/S2"
  test "Axonn's gates plug in through .gatehouse.exs and keep the table's steps" do
    assert config()[:gates] == @ops_gates
    assert Code.ensure_loaded?(@ops_gates), "Ops.Gates is not loaded"

    assert @gate in List.flatten(
             Keyword.get_values(@ops_gates.module_info(:attributes), :behaviour)
           )

    for gate <- [:precommit, :prepush] do
      steps = apply(@ops_gates, :steps, [gate])

      assert Enum.all?(steps, &(is_struct(&1) and &1.__struct__ == @step)),
             "#{gate}: not Gatehouse.Step"

      assert Enum.map(steps, & &1.name) == table_steps(gate),
             "#{gate}: steps differ from gates.md"
    end
  end

  @tag scenario: "verification/FR-064/S3"
  test "every public module of the package is documented" do
    modules = package_modules()
    assert modules != []

    for module <- modules do
      {:docs_v1, _, _, _, moduledoc, _, _} = Code.fetch_docs(module)

      cond do
        moduledoc == :hidden -> :ok
        function_exported?(module, :run, 1) and Mix.Task.shortdoc(module) -> :ok
        true -> assert match?(%{"en" => text} when text != "", moduledoc), inspect(module)
      end
    end
  end

  @tag scenario: "verification/FR-065/S1"
  test "no file loads ops code by path" do
    files =
      tracked([
        "apps/*.ex",
        "apps/*.exs",
        "packages/*.ex",
        "packages/*.exs",
        "ops/lib",
        "mix.exs"
      ])

    for file <- files, not String.contains?(file, "/deps/") do
      refute read(file) =~ ~r/Code\.require_file\([^)]*ops\/lib/, file
    end
  end

  @tag scenario: "verification/FR-065/S2"
  test "ops is a dev and test path dependency, and it takes gatehouse the same way" do
    dev_only = ~r/only:\s*\[:dev,\s*:test\],\s*runtime:\s*false/

    for file <- ["mix.exs", "apps/axonn/mix.exs"] do
      [entry] = Regex.run(~r/\{:axonn_ops,[^}]*\}/, read(file)) || [nil]
      assert entry, "#{file} has no :axonn_ops dependency"
      assert entry =~ ~r/path:/ and entry =~ dev_only, entry
    end

    [entry] = Regex.run(~r/\{:gatehouse,[^}]*\}/, read("ops/mix.exs")) || [nil]
    assert entry && entry =~ ~r/path:/ && entry =~ dev_only, "ops/mix.exs: #{inspect(entry)}"
  end

  @tag scenario: "verification/FR-065/S3"
  test "the gate aliases call the package's tasks" do
    mix = read("mix.exs")
    assert mix =~ ~r/precommit:\s*\[?"gatehouse\.run precommit"/
    assert mix =~ ~r/prepush:\s*\[?"gatehouse\.run prepush"/
    assert mix =~ ~r/fix:\s*\[?"gatehouse\.fix"/
  end
end

defmodule Axonn.Promoted.ExtractTheDevToolingIntoTheFramework.GraphEngineTest do
  @moduledoc """
  Promoted out of the archived change extract-the-dev-tooling-into-the-framework.

  `verification/FR-067`: the layer and context-graph engine is `Gatehouse.Graph`.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @graph Module.concat([Gatehouse, Graph])

  @tag scenario: "verification/FR-067/S1"
  test "the engine names no framework" do
    {out, 0} =
      System.cmd(
        "git",
        [
          "ls-files",
          "--",
          "packages/gatehouse/lib/gatehouse/graph",
          "packages/gatehouse/lib/gatehouse/graph.ex"
        ],
        cd: @root
      )

    files = String.split(out, "\n", trim: true)
    assert "packages/gatehouse/lib/gatehouse/graph.ex" in files

    for file <- files do
      refute File.read!(Path.join(@root, file)) =~ ~r/\b(?:Ash|Spark|Foundry)\b/, file
    end
  end

  @tag scenario: "verification/FR-067/S2"
  test "a rank violation is found from given edges" do
    config = [
      layers: [core: ["lib/shop/"]],
      contexts: [
        {Shop.Orders, layer: :core, rank: 1, dir: "lib/shop/orders", exports: [Shop.Orders]},
        {Shop.Basket, layer: :core, rank: 2, dir: "lib/shop/basket", exports: [Shop.Basket]}
      ],
      baseline: []
    ]

    edges = [{Shop.Orders, Shop.Basket, 1}, {Shop.Basket, Shop.Orders, 1}]
    messages = for f <- apply(@graph, :violations, [edges, config]), do: f.message

    assert Enum.count(messages, &(&1 =~ "Shop.Orders -> Shop.Basket")) == 1
    refute Enum.any?(messages, &(&1 =~ "Shop.Basket -> Shop.Orders"))
  end

  @tag scenario: "verification/FR-067/S3"
  test "Axonn configures the engine" do
    {config, _} = Code.eval_file(Path.join(@root, ".gatehouse.exs"))
    graph = Keyword.fetch!(config, :graph)

    assert graph[:layers] == "ops/layers.exs"
    assert graph[:contexts] == "ops/contexts.exs"
    assert graph[:baseline] == "ops/baselines/domain_graph.tsv"
  end
end

defmodule Axonn.Promoted.ExtractTheDevToolingIntoTheFramework.OpenspecPackageTest do
  @moduledoc """
  Promoted out of the archived change extract-the-dev-tooling-into-the-framework.

  `verification/FR-068`: the OpenSpec process checks are the `gatehouse_openspec` package, configured by paths.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @package "packages/gatehouse_openspec"
  @scenario_links Module.concat([Gatehouse, OpenSpec, ScenarioLinks])

  defp read(path), do: File.read!(Path.join(@root, path))

  defp tracked(globs) do
    {out, 0} = System.cmd("git", ["ls-files", "--" | globs], cd: @root)
    String.split(out, "\n", trim: true)
  end

  defp write_files(root, files) do
    for {path, text} <- files do
      path = Path.join(root, path)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, text)
    end
  end

  @tag scenario: "verification/FR-068/S1"
  test "the package names no product and depends only on gatehouse" do
    files = tracked(["#{@package}/lib", "#{@package}/mix.exs"])
    assert Enum.any?(files, &String.ends_with?(&1, ".ex")), "#{@package}/lib is empty"

    for file <- files do
      refute read(file) =~ ~r/\b(?:Axonn|AxonnWeb)\b|\bOps\.|\b(?:apps|ops)\//, file
    end

    mix = read("#{@package}/mix.exs")
    deps = Regex.scan(~r/\{:(\w+),/, mix |> String.split("defp deps", parts: 2) |> List.last())
    names = Enum.map(deps, &List.last/1)
    assert "gatehouse" in names
    assert names -- ["gatehouse", "ex_doc", "stream_data"] == []
  end

  @tag scenario: "verification/FR-068/S2"
  test "Axonn configures the package and keeps no copy of its checks" do
    {config, _} = Code.eval_file(Path.join(@root, ".gatehouse.exs"))

    assert Module.concat([Gatehouse, OpenSpec]) in Keyword.get(config, :extensions, [])
    assert config[:openspec][:unlinked] == "ops/baselines/unlinked_scenarios.baseline"

    gone =
      ~w(ops/lib/scenario_links.ex ops/lib/grader_refs.ex ops/lib/promoted_pointers.ex
         ops/lib/mutation/record.ex apps/axonn/dev/mix_tasks/openspec.ids.check.ex
         apps/axonn/dev/mix_tasks/openspec.status.check.ex
         apps/axonn/dev/mix_tasks/openspec_check/tree.ex
         apps/axonn/dev/mix_tasks/openspec_check/archived_scenarios.ex
         apps/axonn/dev/mix_tasks/openspec_check/scenario_links.ex)

    for path <- gone, do: refute(File.exists?(Path.join(@root, path)), path)
  end

  @tag :tmp_dir
  @tag scenario: "verification/FR-068/S3"
  test "an unlinked scenario is found in a fixture project", %{tmp_dir: root} do
    write_files(root, %{
      ".gatehouse.exs" => """
      [extensions: [Gatehouse.OpenSpec],
       openspec: [root: "openspec", trees: ["apps"], source_dirs: ["lib"], unlinked: "unlinked.baseline"]]
      """,
      "unlinked.baseline" => "",
      "openspec/specs/shop/spec.md" => """
      ## Requirements

      ### Requirement: `shop/FR-001` — a basket holds items

      The basket SHALL hold items.

      #### Scenario: unlinked {#shop/FR-001/S1}
      - **WHEN** nothing
      - **THEN** nothing

      #### Scenario: linked {#shop/FR-001/S2}
      - **WHEN** nothing
      - **THEN** nothing
      """,
      "apps/shop/test/basket_test.exs" => """
      defmodule Shop.BasketTest do
        use ExUnit.Case, async: true

        @tag scenario: "shop/FR-001/S2"
        test "linked", do: assert(true)
      end
      """
    })

    messages = for f <- apply(@scenario_links, :findings, [root]), do: f.message

    assert Enum.count(messages, &(&1 =~ "shop/FR-001/S1")) == 1
    refute Enum.any?(messages, &(&1 =~ "shop/FR-001/S2"))
  end
end

defmodule Axonn.Promoted.ExtractTheDevToolingIntoTheFramework.TestSelectionTest do
  @moduledoc """
  Promoted out of the archived change extract-the-dev-tooling-into-the-framework.

  `testing/FR-064`: test selection, recording and lanes come from `gatehouse`, configured by globs.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)

  defp read(path), do: File.read!(Path.join(@root, path))

  defp tracked(globs) do
    {out, 0} = System.cmd("git", ["ls-files", "--" | globs], cd: @root)
    String.split(out, "\n", trim: true)
  end

  @tag scenario: "testing/FR-064/S1"
  test "Axonn's selection is configured in .gatehouse.exs, and the package holds no Axonn path" do
    {config, _} = Code.eval_file(Path.join(@root, ".gatehouse.exs"))
    tests = Keyword.fetch!(config, :tests)

    for key <- [:sources, :tests, :globals],
        do: assert(tests[key] not in [nil, []], "tests: #{key}")

    assert tests[:store] == "axonn-test-passes"

    files = tracked(["packages/gatehouse/lib/gatehouse/tests"])
    assert files != []
    for file <- files, do: refute(read(file) =~ ~r{\b(?:apps|packages)/}, file)
  end

  @tag scenario: "testing/FR-064/S2"
  test "the kit attaches the recorder from its optional dependency, and no helper path-loads it" do
    helpers = tracked(["packages/*/test/test_helper.exs"])
    kit = tracked(["packages/lagrange_test_kit/lib"])

    for file <- helpers ++ kit do
      refute read(file) =~ ~r{ops/lib/test_closure/recorder\.ex|Ops\.TestClosure\.Recorder}, file
    end

    assert read("packages/lagrange_test_kit/lib/lagrange_test_kit.ex") =~ "Gatehouse.Tests.Recorder"
    assert read("packages/lagrange_test_kit/mix.exs") =~ ~r/\{:gatehouse,[^}]*optional:\s*true/
  end

  @tag scenario: "testing/FR-064/S3"
  test "the lane aliases call the package and the lane runner left mix.exs" do
    mix = read("mix.exs")
    assert mix =~ ~r/"test\.affected":\s*\[?[^\n]*"gatehouse\.affected/
    assert mix =~ ~r/"test\.lanes":\s*\[?[^\n]*"gatehouse\.lanes/
    assert mix =~ ~r/"test\.quarantine":\s*\[?[^\n]*"gatehouse\.quarantine/

    for name <- ~w(test_side_by_side retry_failures partitioned) do
      refute mix =~ ~r/defp? #{name}\b/, name
    end
  end
end
