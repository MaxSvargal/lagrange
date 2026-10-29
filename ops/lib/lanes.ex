defmodule Ops.Lanes do
  @moduledoc """
  Lagrange's lane table for `Gatehouse.Tests.Lanes` (`testing/FR-064`): one
  lane per package with a test helper and one for `ops`, and the contract,
  tier and live sets.
  """
  @behaviour Gatehouse.Tests.Lanes.Table

  alias Gatehouse.Tests.{Affected, Closure, Store}

  @root Path.expand("../..", __DIR__)

  @impl true
  def base_lanes do
    env = lane_env()

    Enum.flat_map(test_dirs(), fn
      "packages/" <> name = dir ->
        [{name, dir, [], [{"MIX_DEPS_PATH", deps()} | env]}]

      "ops" = dir ->
        [{"ops", dir, [], env}]
    end)
  end

  @impl true
  def split(_name), do: :single

  @impl true
  def prepare(lanes, _dir) do
    seed_builds(@root, for({_, "packages/" <> _ = dir, _, _} <- lanes, uniq: true, do: dir))
    lanes
  end

  @doc """
  Seeds each of `dirs`' missing test build of a Hex dependency from a
  sibling package's, else from the main checkout's when `root` is a linked
  worktree, by copy-on-write clone where the disk has it, so the packages
  and worktrees compile each shared dependency once. A dependency a package's
  `config/` configures, and a `lagrange_*` path dependency, is never seeded.
  """
  def seed_builds(root, dirs) do
    libs = Map.new(dirs, &{&1, Path.join([root, &1, "_build/test/lib"])})

    sources =
      for lib <- Map.values(libs) ++ main_libs(root),
          {:ok, deps} <- [File.ls(lib)],
          dep <- deps,
          not String.starts_with?(dep, "lagrange"),
          File.dir?(Path.join([lib, dep, "ebin"])),
          reduce: %{} do
        acc -> Map.put_new(acc, dep, Path.join(lib, dep))
      end

    for {dir, lib} <- libs,
        configured = configured(Path.join(root, dir)),
        {dep, source} <- sources,
        dep not in configured,
        target = Path.join(lib, dep),
        not File.exists?(target) do
      File.mkdir_p!(lib)
      clone(source, target)
    end

    :ok
  end

  defp main_libs(root) do
    with {out, 0} <-
           System.cmd("git", ["rev-parse", "--show-toplevel", "--git-common-dir"], cd: root),
         [top, common] <- String.split(out, "\n", trim: true),
         true <- physical(top) == physical(root),
         main = Path.dirname(Path.expand(common, root)),
         true <- physical(main) != physical(root) do
      Path.wildcard(Path.join(main, "packages/*/_build/test/lib"))
    else
      _ -> []
    end
  end

  defp physical(dir) do
    case System.cmd("pwd", ["-P"], cd: dir) do
      {out, 0} -> String.trim(out)
      _ -> dir
    end
  end

  defp configured(dir) do
    for file <- Path.wildcard(Path.join(dir, "config/*.exs")),
        [_, app] <- Regex.scan(~r/^\s*config\s+:(\w+)/m, File.read!(file)),
        uniq: true,
        do: app
  end

  defp clone(source, target) do
    case System.cmd("cp", ["-c", "-R", source, target], stderr_to_stdout: true) do
      {_, 0} -> :ok
      _ -> File.cp_r!(source, target)
    end
  end

  @impl true
  def compiled(_own_build), do: []

  @impl true
  def held(root, tests), do: Ops.TierLanes.held(root, tests)

  @impl true
  def held_tags do
    Ops.TierLanes.gate([]) |> Enum.map(&to_string(elem(&1, 0))) |> Enum.uniq()
  end

  @impl true
  def gate_lanes(_args), do: contract_lanes([]) ++ due_tiers()

  @impl true
  def named_lanes("contracts", changes), do: contract_lanes(changes)
  def named_lanes("tiers", _args), do: due_tiers()
  def named_lanes("live", _args), do: Enum.map(Ops.TierLanes.live(&suite_env/1), &elem(&1, 1))

  @impl true
  def at_once, do: env_count("LAGRANGE_TEST_LANES")

  @impl true
  def partitions, do: env_count("LAGRANGE_TEST_PARTITIONS")

  @impl true
  def cases, do: env_count("LAGRANGE_TEST_CASES")

  @impl true
  def db_connections, do: LagrangeTestKit.Database.max_connections()

  @impl true
  def suite_env("packages/" <> _), do: [{"MIX_DEPS_PATH", deps()} | lane_env()]
  def suite_env(_suite), do: lane_env()

  @doc """
  A lane per package the graders' `contract.yaml` scenarios name, `ops` for a
  grader no scenario names. `changes` narrows the run to those change ids;
  with none, a draft's graders and a contract's fixtures stay out.
  """
  def contract_lanes(changes) do
    apps = contract_apps()

    @root
    |> Path.join("openspec/changes/*/contract/**/*_test.exs")
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, @root))
    |> Enum.reject(&String.contains?(&1, "/contract/fixtures/"))
    |> Enum.filter(fn path ->
      change = Enum.at(Path.split(path), 2)
      if changes == [], do: not draft?(change), else: change in changes
    end)
    |> Enum.group_by(&Map.get(apps, &1, "ops"))
    |> Enum.sort()
    |> Enum.map(fn {app, files} ->
      {dir, up} = if app == "ops", do: {"ops", "../"}, else: {"packages/" <> app, "../../"}

      {"contracts-" <> app, dir, ["--exclude", "pending" | Enum.map(files, &(up <> &1))],
       suite_env(dir)}
    end)
  end

  @doc "The tier lanes with a tagged file no pass is recorded for in the tier's own store."
  def due_tiers do
    if :os.type() != {:unix, :linux} do
      Mix.shell().info(
        "linux_bind_mount: not run, this host is not Linux and its Docker VM remaps uids across a bind mount"
      )
    end

    store = Store.default(@root)
    graph = Affected.graph(@root, store)
    Enum.flat_map(Ops.TierLanes.gate(&suite_env/1), &due_tier(elem(&1, 1), graph, store))
  end

  defp due_tier({name, dir, ["--only", tag], env}, graph, passes) do
    store = Path.join([Path.dirname(passes), "lagrange-test-tiers", tag])

    files =
      for test <- graph.tests,
          Closure.app_dir(test) == dir,
          Ops.TierLanes.tagged?(File.read!(Path.join(@root, test)), tag),
          do: test

    case Closure.unpassed_in(graph, store, files) do
      [] ->
        Mix.shell().info("#{name}: #{length(files)} tagged files, every one recorded passing")
        []

      due ->
        selection = Affected.selection(graph, store, due)
        args = ["--only", tag | Enum.map(due, &Path.relative_to(&1, dir))]
        [{name, dir, args, [{"GATEHOUSE_TEST_PASSES", selection.run} | env]}]
    end
  end

  defp due_tier(lane, _graph, _store), do: [lane]

  defp draft?(change) do
    case File.read(Path.join([@root, "openspec/changes", change, ".openspec.yaml"])) do
      {:ok, yaml} -> yaml =~ ~r/^status:\s*draft\s*$/m
      _ -> false
    end
  end

  defp contract_apps do
    for yaml <- Path.wildcard(Path.join(@root, "openspec/changes/*/contract.yaml")),
        scenario <- yaml |> File.read!() |> String.split(~r/^\s*- /m),
        [_, test] <- [Regex.run(~r/^\s*test:\s*(\S+)/m, scenario)],
        [_, app] <- [Regex.run(~r/^\s*app:\s*(\w+)/m, scenario)],
        into: %{},
        do: {Path.relative_to(Path.join(Path.dirname(yaml), test), @root), app}
  end

  defp test_dirs do
    ["packages/*/test/test_helper.exs", "ops/test/test_helper.exs"]
    |> Enum.flat_map(&Path.wildcard(Path.join(@root, &1)))
    |> Enum.map(&(&1 |> Path.dirname() |> Path.dirname() |> Path.relative_to(@root)))
    |> Enum.sort()
  end

  defp deps, do: Path.join(@root, "deps")

  defp lane_env, do: [{"MIX_ENV", "test"}]

  defp env_count(name) do
    case Integer.parse(System.get_env(name, "")) do
      {count, ""} when count > 0 -> count
      _unset -> nil
    end
  end
end
