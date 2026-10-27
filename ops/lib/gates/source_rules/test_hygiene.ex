defmodule Ops.Gates.SourceRules.TestHygiene do
  @moduledoc """
  `LagrangeGen.TestHygiene`'s rows over every test tree (`testing/FR-053`): a hit
  on a line the diff adds is refused with its replacement, and the hits
  already in a tree count against its `test.ceiling` row, whose overflow is
  reported (`testing/FR-059`). A root that is not its own git repository
  counts every line as added.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [files: 2, lines: 4, rule: 2]

  alias LagrangeGen.TestHygiene, as: Rows

  @tests [
    "apps/*/test/**/*.{ex,exs}",
    "apps/*/dev/test_kit/**/*.ex",
    "packages/*/test/**/*.{ex,exs}",
    "ops/test/**/*.{ex,exs}"
  ]
  @projects "{apps,packages}/*"
  @engine_lib "packages/lagrange_engine/lib/**/*.ex"
  @product_apps ["apps/axonn", "apps/axonn_web", "apps/axonn_admin"]
  @practices "docs/agents/testing-practices.md"
  @since "hold-every-test-tree-to-one-hygiene-rule-set"
  @permitted %{
    internet_host: %{
      "ops/test/promoted/hold_every_test_tree_to_one_hygiene_rule_set/test_hygiene_test.exs" =>
        "the hygiene graders write each row's hit into the trees they check",
      "apps/axonn/test/promoted/take_payments_through_ameriabank/ameriabank_bindings_test.exs" =>
        "the bank's SOAP namespace URIs, never dialed",
      "apps/axonn/test/promoted/take_payments_through_ameriabank/support/ameriabank_bank_stub.ex" =>
        "the bank's SOAP namespace URIs, never dialed"
    },
    put_env: %{
      "packages/lagrange_ai/test/test_helper.exs" =>
        "points the node-wide Req options at the fake before any test starts",
      "apps/axonn/test/promoted/take_payments_through_ameriabank/support/ameriabank_env.ex" =>
        "lagrange_payments reads :providers and :fake from the node's env, which no per-process config reaches"
    },
    sleep: %{
      "packages/lagrange_gen/test/lagrange_gen/generated_app_gates_test.exs" =>
        "the generated-app gate graders write a sleeping test for the hygiene check to find",
      "packages/lagrange_engine/test/promoted/let_the_kit_drive_stages/kit_settles_stages_test.exs" =>
        "the stage-cap graders hold slots with sleeping stages",
      "apps/axonn/test/promoted/hold_every_test_tree_to_one_hygiene_rule_set/generated_app_advice_test.exs" =>
        "the hygiene graders write each row's hit into the trees they check",
      "ops/test/promoted/hold_every_test_tree_to_one_hygiene_rule_set/test_hygiene_test.exs" =>
        "the hygiene graders write each row's hit into the trees they check"
    },
    support_require: %{
      "packages/lagrange_browser/test/test_helper.exs" =>
        "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_media/test/test_helper.exs" =>
        "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_canvas/test/test_helper.exs" =>
        "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_fonts/test/test_helper.exs" =>
        "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_site/test/test_helper.exs" =>
        "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_web_kit/test/test_helper.exs" =>
        "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_ai/test/test_helper.exs" => "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_app/test/test_helper.exs" => "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_gen/test/test_helper.exs" => "loads the mutant `GATEHOUSE_MUTANT` names",
      "packages/lagrange_payments/test/test_helper.exs" =>
        "loads the mutant `GATEHOUSE_MUTANT` names",
      "apps/axonn/test/axonn/engine/drop_the_old_engine_names_migration_test.exs" =>
        "loads the migration module, which a migrated database has not compiled",
      "apps/axonn/test/axonn/hosting/availability_backfill_test.exs" =>
        "loads the migration module, which a migrated database has not compiled",
      "apps/axonn/test/axonn/hosting/production_environment_backfill_test.exs" =>
        "loads the migration module, which a migrated database has not compiled",
      "apps/axonn/test/axonn/hosting/drop_the_old_platform_names_migration_test.exs" =>
        "loads the migration module, which a migrated database has not compiled"
    },
    polls: %{
      "packages/lagrange_engine/test/promoted/let_the_kit_drive_stages/kit_settles_stages_test.exs" =>
        "the stage-cap graders time how long the kit's settle waits",
      "apps/axonn_web/test/support/frame_probe.ex" =>
        "a reseed detaches the design frame with no event to wait on, so the lookup retries",
      "apps/axonn_web/test/axonn_web/frame_probe_test.exs" =>
        "the frame recorder is a bare process with no reply to wait on",
      "packages/lagrange_model_access/test/support/eventually.ex" =>
        "the package's wait primitive, which the subprocess tests use where no event is emitted"
    },
    process_internals: %{
      "apps/axonn_web/test/support/browser_merge.ex" =>
        "the browser client's proxy merges the view's own state"
    },
    oban_testing_use: %{
      "apps/axonn/test/support/data_case.ex" => "the case template that declares it",
      "apps/axonn_web/test/support/conn_case.ex" => "the case template that declares it",
      "apps/axonn_admin/test/support/conn_case.ex" => "the case template that declares it",
      "apps/axonn_web/test/axonn_web/browser/studio_shell_test.exs" =>
        "a browser helper module beside the test, on no case template"
    },
    os_env: %{
      "apps/axonn/test/contract/maintenance_switches_test.exs" =>
        "reads config/runtime.exs, which reads the switches from the OS environment"
    },
    wall_clock: %{
      "packages/lagrange_engine/lib/lagrange/engine/clock.ex" =>
        "the engine clock is the one reader of the wall clock"
    }
  }

  @impl true
  def rules do
    memo = make_ref()

    rows = for row <- Rows.rules(), do: rule(to_string(row.name), &refused(&1, row, memo))

    rows ++
      [rule("hygiene_permitted", &stale(&1, memo)), rule("hygiene_ceiling", &over(&1, memo))]
  end

  @doc """
  Lowers each tree's `test.ceiling` rows to their counts under `root`; `seed:
  true` also writes a missing row at its count.
  """
  def lower(root, opts \\ []) do
    counts = counts(root, scan(root, make_ref()).hits)

    for tree <- counts |> Map.keys() |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.sort(),
        path = Path.join([root, tree, "test.ceiling"]),
        text = if(File.regular?(path), do: File.read!(path), else: ""),
        lowered = lower_text(text, tree, counts, opts[:seed]),
        lowered != text do
      File.write!(path, lowered)
      Path.join(tree, "test.ceiling")
    end
  end

  defp lower_text(text, tree, counts, seed?) do
    held = ceilings(text)

    lowered =
      text
      |> String.split("\n")
      |> Enum.map(fn line ->
        with [key, n | _] <- String.split(line),
             {:ok, rule} <- rule_of(key),
             false <- rule == :polls and tree in @product_apps,
             count = Map.get(counts, {tree, rule}, 0),
             true <- count < String.to_integer(n) do
          String.replace(line, ~r/^(\S+\s+)\d+/, "\\g{1}#{count}")
        else
          _ -> line
        end
      end)
      |> Enum.join("\n")

    missing =
      for row <- Rows.rules(),
          count = Map.get(counts, {tree, row.name}, 0),
          count > 0,
          not Map.has_key?(held, row_key(row.name)),
          do: "#{row_key(row.name)} #{count} # change: #{@since}\n"

    cond do
      !seed? or missing == [] -> lowered
      text == "" -> "# #{tree}'s test-hygiene rows (testing/FR-053).\n" <> Enum.join(missing)
      true -> String.trim_trailing(lowered, "\n") <> "\n" <> Enum.join(missing)
    end
  end

  defp refused(root, row, memo) do
    %{hits: hits, added: added, origins: origins} = scan(root, memo)
    own = Enum.filter(hits, fn {_rel, rule, _line} -> rule == row.name end)
    counts = Enum.frequencies_by(own, &elem(&1, 0))

    for {rel, _rule, line} <- own,
        added?(added, rel, line),
        counts[rel] > before(root, origins, rel, row.name),
        do: %{
          file: rel,
          line: line,
          message: "use #{row.instead} #{row.hint} (#{@practices}##{row.anchor})"
        }
  end

  defp stale(root, memo) do
    %{matched: matched} = scan(root, memo)

    for {rule, entries} <- Enum.sort(@permitted),
        {rel, reason} <- Enum.sort(entries),
        not MapSet.member?(matched, {rel, rule}),
        do: %{
          file: rel,
          line: nil,
          message: "permitted for #{rule} (#{reason}), but no longer matches; drop it"
        }
  end

  defp over(root, memo) do
    counts = counts(root, scan(root, memo).hits)

    for {{tree, rule}, count} <- Enum.sort(counts),
        key = row_key(rule),
        ceiling = Map.get(tree_ceilings(root, tree), key, 0),
        count > ceiling,
        do: %{
          file: Path.join(tree, "test.ceiling"),
          line: nil,
          report: true,
          message: "#{key} #{count} > #{ceiling}; a new hit raises it, `mix fix` lowers it"
        }
  end

  defp counts(_root, hits) do
    hits
    |> Enum.map(fn {rel, rule, _line} -> {tree(rel), rule} end)
    |> Enum.reject(fn {tree, rule} -> rule == :polls and tree in @product_apps end)
    |> Enum.frequencies()
  end

  defp tree(rel), do: rel |> Path.split() |> Enum.take(2) |> Path.join()

  defp row_key(:polls), do: "polls"
  defp row_key(rule), do: "hygiene_#{rule}"

  defp rule_of("polls"), do: {:ok, :polls}

  defp rule_of("hygiene_" <> name) do
    case Enum.find(Rows.rules(), &(to_string(&1.name) == name)) do
      nil -> :error
      row -> {:ok, row.name}
    end
  end

  defp rule_of(_key), do: :error

  defp tree_ceilings(root, tree) do
    path = Path.join([root, tree, "test.ceiling"])
    if File.regular?(path), do: ceilings(File.read!(path)), else: %{}
  end

  defp ceilings(text) do
    for line <- String.split(text, "\n"),
        [key, n | _] <- [String.split(line)],
        not String.starts_with?(key, "#"),
        Integer.parse(n) != :error,
        into: %{},
        do: {key, String.to_integer(n)}
  end

  defp scan(root, memo) do
    key = {__MODULE__, memo, root}

    case Process.get(key) do
      nil ->
        scan = scan(root)
        Process.put(key, scan)
        scan

      scan ->
        scan
    end
  end

  defp scan(root) do
    md5 = Rows.module_info(:md5)

    tests =
      for rel <- files(root, @tests),
          {rule, line} <- lines(root, rel, {:hygiene, md5}, &test_hits/1),
          do: {rel, rule, line}

    clocks =
      for %{trees: {:clock, globs}} = row <- Rows.rules(),
          rel <- files(root, [@engine_lib | Enum.map(globs, &Path.join(@projects, &1))]),
          line <- lines(root, rel, {:hygiene, row.name, md5}, &clock_lines(&1, row.name)),
          do: {rel, row.name, line}

    all = tests ++ clocks

    %{
      hits:
        Enum.reject(all, fn {rel, rule, _} ->
          Map.has_key?(Map.get(@permitted, rule, %{}), rel)
        end),
      matched: MapSet.new(all, fn {rel, rule, _} -> {rel, rule} end),
      added: added(root),
      origins: origins(root)
    }
  end

  defp test_hits(source), do: for(f <- Rows.findings(source), do: {f.rule, f.line})

  defp clock_lines(source, name), do: for(f <- Rows.findings(source, [name]), do: f.line)

  defp added?(:all, _rel, _line), do: true

  defp added?(added, rel, line) do
    case Map.get(added, rel) do
      nil -> false
      :all -> true
      lines -> MapSet.member?(lines, line)
    end
  end

  defp added(root) do
    with {"\n", 0} <- git(root, ["rev-parse", "--show-prefix"]),
         {diff, 0} <- git(root, ["diff", "--unified=0", "--no-color", "--no-ext-diff", "HEAD"]),
         {untracked, 0} <- git(root, ["ls-files", "--others", "--exclude-standard"]) do
      untracked
      |> String.split("\n", trim: true)
      |> Map.new(&{&1, :all})
      |> Map.merge(Rows.added_lines(diff))
    else
      _ -> :all
    end
  end

  defp origins(root) do
    case git(root, ["diff", "--name-status", "-M", "HEAD"]) do
      {status, 0} ->
        for line <- String.split(status, "\n", trim: true),
            [kind, from | rest] = String.split(line, "\t"),
            into: %{},
            do: if(String.starts_with?(kind, "R"), do: {hd(rest), from}, else: {from, from})

      _ ->
        %{}
    end
  end

  defp before(root, origins, rel, rule) do
    with {:ok, origin} <- Map.fetch(origins, rel),
         {source, 0} <- git(root, ["show", "HEAD:" <> origin]) do
      source |> Rows.findings([rule]) |> length()
    else
      _ -> 0
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)
end
