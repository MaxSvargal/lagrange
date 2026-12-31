defmodule Gatehouse.Tests.Settings do
  # lint.comments:long
  @moduledoc """
  The `tests:` section of `.gatehouse.exs`, compiled: which files are
  sources, tests and globals, how deep a test's own app directory sits, the
  tags that make a test serial or keep it off a shared machine, the ports
  file, the pass store's name, the lane table and the parts a gate splits
  the selection into, the tags that key a test (`key_tags:`, the first
  one a test holds wins), when a test is flaky (`flake:`), the project's
  tier file (`tiers:`), the idle cores the lane pool keeps free
  (`headroom:`, `testing/FR-1242`) and a step's targets (`targets:`).
  `offload_wait:` (seconds, 60) is how long a plain `mix precommit` waits for
  a local gate slot before it asks the loop host (`Gatehouse.GateSlot.Offload`,
  `testing/FR-1247`). `item_floor:` (`[files: 4, seconds: 20]`) is the smallest
  item a step's cut makes, its seconds the smallest lane prediction a
  directory's ratio counts (`testing/FR-1303`, `testing/FR-1304`);
  `merge_floor:` (seconds, none) replaces the measured floor of
  `testing/FR-1331`; `fallback_test_ms:` (100) is the time a test of an
  unrecorded file counts when the store records no test (`testing/FR-1606`);
  `long_pole:` (0.5, 0 off) is the share of a step's
  predicted wall time from which an item starts first (`testing/FR-1360`);
  `admission_window:` (5) is how many idle readings the
  lane pool averages (`testing/FR-1305`). `fixture_builders:`
  (`[{module, function}]`, none) names the builders a `setup` that ignores
  its context may not call, read by `LagrangeGen.TestHygiene`'s
  `setup_rebuilds` rule (`testing/FR-1100`). `retired_helpers:`
  (`[{key, matcher, replacement}]`, none) names the helpers
  `Gatehouse.Tests.RetiredHelpers` holds to their rows (`testing/FR-1838`). None changes a test's key. `inert_uses:` names the
  modules whose `use` does not drive the module that has it in the node
  reach (`testing/FR-1296`). `closure:` (`:node`, or `:module`) is the closure mode when
  `GATEHOUSE_CLOSURE` names none (`testing/FR-1298`).

  `scenario_tags:` (`[:scenario]`) names the tags that carry a test's scenario ids,
  the one vocabulary of the results and the archive check: unset, they are
  `key_tags:` less `:subject`, and unset `key_tags:` are `:subject` and them.
  `scenario_results:` (none) names the JSON file `LagrangeTestKit.ScenarioReport`
  merges each run's latest result per scenario into (`testing/FR-1536`); it
  changes no test's key. `quarantine_ceiling:` (`:report`, or `:fail`) says what a
  count over a suite's `quarantine` row does to its step (`testing/FR-12289`).
  `recorded_links:` (`ops/baselines/recorded_links.tsv`) is the file of the
  links only a run shows (`testing/FR-12206`).

  `partitions:` (`:auto`, or a positive integer; `1` runs unsplit) is how
  many partitions a full run (`mix gatehouse.lanes` with no arguments) splits
  each `:partitioned` lane into (`testing/FR-1418`), after the lane table's
  `partitions/0` and `GATEHOUSE_TEST_PARTITIONS`. `:auto` is the seat's CPUs
  (`Gatehouse.HeavyRun.Seat.cpus/0`) over the host's heavy seats
  (`GATEHOUSE_HOST_HEAVY_RUNS`, else the product's), held between 2 and 8.
  It keys no test. Every lane starts with `GATEHOUSE_LANE_CASES`, the `--max-cases` the lane
  pool resized it to (`testing/FR-1419`); a pinned `cases/0` total is spread
  over a full run's partitions. The pool holds a further lane while the
  seat's five-minute load is at or over its ceiling (`testing/FR-1420`). A
  full run prints each lane's and partition's totals and a red partition's
  rerun command (`testing/FR-1421`).

  A product that splits its suite this way sizes its test database pool from
  `GATEHOUSE_LANE_CASES`, drops `cases/0` from its lane table, and keeps one
  test database per partition (`MIX_TEST_PARTITION` in its name).
  """
  @moduledoc tier: :extension

  defstruct [
    :root,
    :source,
    :test,
    :exclude,
    :global,
    :serial,
    :shared,
    :tree,
    :walk,
    :digest,
    declared_globals: [],
    app_depth: 0,
    serial_tags: [],
    ports: nil,
    store: "gatehouse-test-passes",
    lanes: nil,
    parts: [],
    suites: "test.ceiling",
    key_tags: [:subject, :scenario],
    flake: [min_events: 2, rate: 0.01, min_runs: 20, days: 28],
    headroom: 2,
    targets: [],
    item_floor: [files: 4, seconds: 20],
    merge_floor: nil,
    fallback_test_ms: 100,
    long_pole: 0.5,
    admission_window: 5,
    inert_uses: [],
    closure: :node,
    partitions: :auto,
    scenario_tags: [:scenario],
    scenario_results: nil,
    quarantine_ceiling: :report,
    recorded_links: nil
  ]

  @flake [min_events: 2, rate: 0.01, min_runs: 20, days: 28]

  # A line that lists the project tree: a listing call beside a path into the
  # project (`testing/FR-1624`).
  @walk ~r/(?:Path\.wildcard|File\.ls!?|ls-files|SourceRules\.(?:files|listed))\b.*(?:__DIR__|@root\b|File\.cwd!|"(?:packages|lib|test|ops|openspec|config|priv|docs)\/)/

  @keys [
    sources: ["{lib,test}/**/*.ex", "test/support/**/*.exs"],
    tests: ["test/**/*_test.exs"],
    exclude: [],
    globals: ["config/**"],
    app_depth: 0,
    serial_tags: [],
    shared_tags: [],
    machine_shared: [],
    ports: nil,
    store: "gatehouse-test-passes",
    lanes: nil,
    parts: [],
    suites: "test.ceiling",
    rule_tests: nil,
    tiers: "ops/tiers.exs",
    key_tags: nil,
    flake: @flake,
    headroom: 2,
    targets: [],
    item_floor: [files: 4, seconds: 20],
    merge_floor: nil,
    fallback_test_ms: 100,
    long_pole: 0.5,
    admission_window: 5,
    inert_uses: [],
    closure: :node,
    fixture_builders: [],
    retired_helpers: [],
    partitions: :auto,
    scenario_tags: nil,
    scenario_results: nil,
    quarantine_ceiling: :report,
    recorded_links: "ops/baselines/recorded_links.tsv",
    # Read by `priv/mix/gate_slot.exs` before compile (`testing/FR-1247`).
    offload_wait: 60
  ]

  @doc "The settings of the project at `root`, cached until its `.gatehouse.exs` changes."
  def get(root \\ Gatehouse.Config.root()) do
    root = Path.expand(root)
    stamp = File.stat(Gatehouse.Config.path(root), time: :posix)
    key = {__MODULE__, root}

    case :persistent_term.get(key, nil) do
      {^stamp, settings} ->
        settings

      _ ->
        settings = build(root, Gatehouse.Config.section(:tests, root))
        :persistent_term.put(key, {stamp, settings})
        settings
    end
  end

  @doc "The settings `section` gives the project at `root`."
  def build(root, given) do
    section = Keyword.validate!(given, @keys)

    %__MODULE__{
      root: root,
      source: Gatehouse.Glob.to_regex(section[:sources]),
      test: Gatehouse.Glob.to_regex(section[:tests]),
      exclude: Gatehouse.Glob.to_regex(section[:exclude]),
      global: Gatehouse.Glob.to_regex(section[:globals]),
      declared_globals:
        Enum.reject(section[:globals], &String.contains?(&1, ["*", "?", "{", "["])),
      serial: tag_regex(section[:serial_tags], :exact),
      shared: shared_regex(section[:shared_tags], section[:machine_shared]),
      tree: ~r/@moduletag\s*\(?\s*closure:\s*:tree\b/,
      walk: @walk,
      digest: digest(given),
      app_depth: section[:app_depth],
      serial_tags: section[:serial_tags],
      ports: section[:ports],
      store: section[:store],
      lanes: section[:lanes],
      parts: section[:parts],
      suites: section[:suites],
      key_tags: key_tags(section),
      flake: Keyword.validate!(section[:flake], @flake),
      headroom: section[:headroom],
      targets: section[:targets],
      item_floor: Keyword.validate!(section[:item_floor], files: 4, seconds: 20),
      merge_floor: section[:merge_floor],
      fallback_test_ms: fallback_test_ms!(section[:fallback_test_ms]),
      long_pole: long_pole!(section[:long_pole]),
      admission_window: section[:admission_window],
      inert_uses: section[:inert_uses],
      closure: closure!(section[:closure]),
      partitions: partitions!(section[:partitions]),
      scenario_tags: section[:scenario_tags] || key_tags(section) -- [:subject],
      scenario_results: section[:scenario_results],
      quarantine_ceiling: quarantine_ceiling!(section[:quarantine_ceiling]),
      recorded_links: section[:recorded_links]
    }
  end

  @doc "Whether `path` is a source file."
  def source?(s, path), do: Regex.match?(s.source, path)

  @doc "Whether `path` is a test file."
  def test?(s, path), do: Regex.match?(s.test, path) and not Regex.match?(s.exclude, path)

  @doc """
  Whether `path` is a global: its change selects every test and its bytes
  are in every key. A lock file never is (`testing/FR-1501`).
  """
  def global?(s, path), do: Regex.match?(s.global, path) and not lock?(path)

  @doc "Whether `path` is a `mix.lock`: its change selects by the dependencies it changed (`testing/FR-1494`)."
  def lock?(path), do: Path.basename(path) == "mix.lock"

  @doc "Whether a change to `path` runs every gate step whole: `.gatehouse.exs`, a global or a lock."
  def whole?(s, path), do: path == ".gatehouse.exs" or global?(s, path) or lock?(path)

  @doc "The app directory a test file runs in, `\"\"` for a single project."
  def app_dir(s, test), do: s |> app_parts(test) |> join()

  @doc "`rel` under the app directory `app`."
  def in_app("", rel), do: rel
  def in_app(app, rel), do: Path.join(app, rel)

  @doc "Whether `path` lies in an app's test tree and is not its test helper."
  def test_tree?(s, path) do
    match?(["test" | _], path |> Path.split() |> Enum.drop(length(app_parts(s, path)))) and
      Path.basename(path) != "test_helper.exs"
  end

  defp app_parts(s, path),
    do: path |> Path.split() |> Enum.take(s.app_depth) |> Enum.take_while(&(&1 != "test"))

  defp join([]), do: ""
  defp join(parts), do: Path.join(parts)

  defp closure!(mode) when mode in [:node, :module], do: mode

  defp closure!(other) do
    raise ArgumentError, "tests: [closure:] must be :node or :module, got: #{inspect(other)}"
  end

  # testing/FR-1418: a full run's partition count, a positive integer or `:auto`.
  defp partitions!(count) when (is_integer(count) and count > 0) or count == :auto, do: count

  defp partitions!(other) do
    raise ArgumentError,
          "tests: [partitions:] must be a positive integer or :auto, got: #{inspect(other)}"
  end

  defp quarantine_ceiling!(mode) when mode in [:report, :fail], do: mode

  defp quarantine_ceiling!(other) do
    raise ArgumentError,
          "tests: [quarantine_ceiling:] must be :report or :fail, got: #{inspect(other)}"
  end

  defp fallback_test_ms!(ms) when is_integer(ms) and ms > 0, do: ms

  defp fallback_test_ms!(other) do
    raise ArgumentError,
          "tests: [fallback_test_ms:] must be a positive integer, got: #{inspect(other)}"
  end

  defp long_pole!(share) when is_number(share) and share >= 0, do: share / 1

  defp long_pole!(other) do
    raise ArgumentError,
          "tests: [long_pole:] must be a number of at least 0, got: #{inspect(other)}"
  end

  # The queue's sizing and order settings, a full run's partition count and the hygiene
  # builders run the same tests, so they leave every key as it was: they are
  # dropped before the defaults fill in, since `Keyword.validate!/2` orders
  # the section by which keys were given.
  @unkeyed [
    :item_floor,
    :merge_floor,
    :fallback_test_ms,
    :long_pole,
    :admission_window,
    :fixture_builders,
    :retired_helpers,
    :partitions,
    :scenario_tags,
    :scenario_results,
    :quarantine_ceiling,
    :recorded_links
  ]

  defp key_tags(section),
    do: section[:key_tags] || [:subject | section[:scenario_tags] || [:scenario]]

  defp digest(given) do
    section =
      given
      |> Keyword.drop(@unkeyed)
      |> Keyword.validate!(@keys)
      |> Keyword.drop(@unkeyed)
      |> Keyword.put(:key_tags, key_tags(Keyword.validate!(given, @keys)))

    :sha256
    |> :crypto.hash(inspect(section, limit: :infinity, printable_limit: :infinity))
    |> Base.encode16(case: :lower)
  end

  defp tag_regex([], _), do: ~r/(?!)/

  defp tag_regex(tags, :exact) do
    names = Enum.map_join(tags, "|", &Regex.escape(Atom.to_string(&1)))

    Regex.compile!(
      "@(?:module|describe)?tag\\s*\\(?\\s*(?::(?:#{names})\\b|(?:#{names}):\\s*true)"
    )
  end

  defp shared_regex(tags, modules) do
    names = Enum.map_join(tags, "|", &Regex.escape(Atom.to_string(&1)))

    tagged =
      if tags == [],
        do: [],
        else: [
          "@(?:module|describe)?tag\\s*\\(?\\s*(?::(?:#{names})\\b|(?:#{names}):\\s*+(?!false\\b))"
        ]

    used =
      for entry <- modules do
        case entry do
          %Regex{source: source} -> source
          module when is_atom(module) -> "^\\s*use\\s+#{Regex.escape(inspect(module))}\\b"
        end
      end

    Regex.compile!(
      Enum.join(tagged ++ [~S{System\.cmd\(\s*"mix",\s*\["test"}] ++ used, "|"),
      "m"
    )
  end
end
