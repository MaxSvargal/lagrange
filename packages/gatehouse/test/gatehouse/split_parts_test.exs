defmodule Gatehouse.SplitPartsTest do
  @moduledoc """
  A long-pole test file split into parts keeps every test of the original
  once, under its name, with the original's async flag and sync reason
  (`testing/FR-1365`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1365: the parts of a split long-pole file hold every
  # test of the original once, keep its async flag and its sync reason

  @root Path.expand("../../../..", __DIR__)

  # The originals at this change's base: the parts that replace each, and
  # the test names it held as {describe, test}, `nil` outside a describe.
  # Editing a part's test name means editing this list in the same commit.
  @splits [
    %{
      original: "packages/gatehouse/test/gatehouse/githooks_commit_gate_test.exs",
      parts: [
        "packages/gatehouse/test/gatehouse/githooks_commit_gate_record_test.exs",
        "packages/gatehouse/test/gatehouse/githooks_commit_gate_standing_test.exs",
        "packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs"
      ],
      async: true,
      sync: nil,
      names: [
        {nil, "a red step refuses the commit and records the red verdict"},
        {nil, "the shadow worktree holds the deps of the checkout"},
        {nil, "the shadow worktree of a clone gets its linked deps by their real path"},
        {nil, "a green commit is made and records an ok verdict on its tree"},
        {nil, "a verdict that stands on the staged tree runs no step"},
        {nil, "a red verdict that stands on the staged tree refuses the commit"},
        {nil, "an unstaged edit does not reach the verdict"},
        {nil, "a commit with no actor runs the steps and a red one is refused"},
        {nil, "a person's commit passes a run that ends environment"}
      ]
    },
    %{
      original: "packages/lagrange_host/test/host_probe_loop_test.exs",
      parts: [
        "packages/lagrange_host/test/host_probe_loop_rows_test.exs",
        "packages/lagrange_host/test/host_probe_loop_accounts_test.exs",
        "packages/lagrange_host/test/host_probe_loop_units_test.exs"
      ],
      async: false,
      sync: "# Sync: cwd -- the task reads the declaration from the working directory",
      names: [
        {"deployment/FR-251/S3",
         "a ready host prints one ok object per account and item and succeeds"},
        {"deployment/FR-251/S1", "a missing tool names the loop owner, the tool and the pin"},
        {"deployment/FR-251/S2",
         "each Claude account is asked once with its directory, and a signed-out one names its sign-in"},
        {"deployment/FR-251/S4",
         "a low watch limit and a bwrap that cannot create a namespace fail with the numbers"},
        {"deployment/FR-251/S4",
         "the floor is the role's value from the declaration, not a constant"},
        {"deployment/FR-251/S5", "docker that does not answer and a named test server"},
        {"deployment/FR-251/S5", "docker that is not rootless"},
        {"deployment/FR-251/S6",
         "a pool account that is the sign-in of another user is asked as that user alone"},
        {"SCR-003 S6",
         "socat, buildx for the rootless engine and the phx_new archive are read back"},
        {"SCR-003 S6",
         "the phx_new archive is read from the account's own Mix home, not the toolchain's"},
        {"SCR-003 S6", "buildx is read with the account's own engine socket"},
        {"LagrangeHost.LoopProbe.items/4",
         "the script reaches the account as a plain argument, with no login shell to expand it"},
        {"LagrangeHost.LoopProbe.items/4/unit",
         "an active unit is ok and is read under the checkout's unit name"},
        {"LagrangeHost.LoopProbe.items/4/unit",
         "an inactive unit warns without watch and fails with it"},
        {"deployment/FR-253/S5",
         "a missing stamp and a stamp older than the lock file or profile warn, a current one is ok"},
        {"deployment/FR-255/S4 compact",
         "single-line JSON in settings and the plugin list resolves the skill"},
        {"deployment/FR-255/S4",
         "the skill from a local copy or an installed enabled plugin is ok, anything else fails"},
        {"deployment/FR-499",
         "a row with assets starts the installed browser once, and a host without one is not asked"},
        {"deployment/FR-499",
         "a browser that lacks a shared library fails naming it, with the converge as the next step"},
        {"the nightly proof's row",
         "a proof service on another mirror prints a fail row and the probe exits 1"},
        {"deployment/FR-566", "a mirror-only row has its mirror row and no other"},
        {"deployment/FR-566", "a checked-out row is still probed in full"}
      ]
    },
    %{
      original: "packages/lagrange_host/test/loop_host_unit_restart_test.exs",
      parts: [
        "packages/lagrange_host/test/loop_host_unit_restart_moved_test.exs",
        "packages/lagrange_host/test/loop_host_unit_restart_quiet_test.exs"
      ],
      async: true,
      sync: nil,
      names: [
        {"deployment/FR-284/S1",
         "a moved checkout restarts the running unit once, after a daemon-reload"},
        {"deployment/FR-284/S2", "a setup that ran restarts the running unit"},
        {"deployment/FR-284/S3", "a stopped unit is enabled and never restarted"},
        {"deployment/FR-284/S3", "a quiet converge touches nothing"},
        {"deployment/FR-284/S3", "a check run restarts nothing"},
        {"deployment/FR-284/S4", "a failed restart is named and does not fail the converge"}
      ]
    },
    %{
      original: "packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs",
      parts: [
        "packages/gatehouse/test/mix/tasks/gatehouse_install_phoenix_settings_test.exs",
        "packages/gatehouse/test/mix/tasks/gatehouse_install_project_test.exs"
      ],
      async: false,
      sync: "# Sync: node_global -- Igniter's test projects run tasks in this node.",
      names: [
        {nil, "a project gets its config, aliases, attributes and driver"},
        {nil, "a new project's config holds itself read-only and runs the read-only step"},
        {nil, "a new product gets a graph section and a graph step on precommit"},
        {"testing/FR-1002",
         "testing/FR-1002/S1 a fresh install points the hooks and adds them to setup"},
        {"testing/FR-1002", "testing/FR-1002/S2 a product's own hooks stay"},
        {nil, "an existing precommit alias is replaced"},
        {nil, "a config already there keeps its globs and gets their lines"},
        {nil, "a second install changes nothing"},
        {"a new Phoenix project", "the installer leaves a new Phoenix project gated"},
        {nil,
         "with gatehouse_openspec and no settings the install enables the plugin and its hooks"},
        {nil, "existing settings and a disabled plugin entry stay"},
        {nil, "an enabled elixir plugin is named in the report and stays enabled"},
        {nil, "without gatehouse_openspec the install leaves the Claude settings alone"}
      ]
    }
  ]

  # Every `test` of a module's source as {describe, name}, the module's
  # `async:` flag and its `# Sync:` comment line, if any.
  def read_part(path) do
    text = File.read!(Path.join(@root, path))
    {:ok, ast} = Code.string_to_quoted(text)

    %{
      names: names(ast, nil),
      async: async(ast),
      sync: Enum.find(String.split(text, "\n"), &(&1 =~ ~r/^\s*# Sync:/)) |> trim()
    }
  end

  defp trim(nil), do: nil
  defp trim(line), do: String.trim(line)

  defp names({:describe, _, [name, [do: block]]}, nil) when is_binary(name),
    do: names(block, name)

  defp names({:test, _, [name | _]}, describe) when is_binary(name), do: [{describe, name}]

  defp names({:__block__, _, body}, describe), do: Enum.flat_map(body, &names(&1, describe))

  defp names({:defmodule, _, [_, [do: block]]}, describe), do: names(block, describe)

  defp names(_node, _describe), do: []

  defp async(ast) do
    {_, flag} =
      Macro.prewalk(ast, nil, fn
        {:use, _, [{:__aliases__, _, [:ExUnit, :Case]}, opts]} = node, nil when is_list(opts) ->
          {node, Keyword.get(opts, :async, false)}

        {:use, _, [{:__aliases__, _, [:ExUnit, :Case]}]} = node, nil ->
          {node, false}

        node, acc ->
          {node, acc}
      end)

    flag
  end

  @tag subject: "testing/FR-1365/S1"
  test "the parts of each split file hold every test of the original once" do
    for split <- @splits do
      refute File.exists?(Path.join(@root, split.original)),
             "#{split.original} still exists beside its parts"

      found = Enum.flat_map(split.parts, &read_part(&1).names)

      assert Enum.sort(found) == Enum.sort(split.names),
             "#{split.original}: parts hold #{inspect(found -- split.names)} " <>
               "beyond and lack #{inspect(split.names -- found)}"

      assert found == Enum.uniq(found),
             "#{split.original}: #{inspect(found -- Enum.uniq(found))} in two parts"
    end
  end

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes,
      do: [
        {"gatehouse", "packages/gatehouse", [], []},
        {"lagrange_host", "packages/lagrange_host", [], []}
      ]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  # The files of this tree that a split names, parts and original alike,
  # copied into a scratch project whose store records `ms` for each.
  defp planned_items(tmp, split, floor, ms) do
    files = Enum.filter([split.original | split.parts], &File.exists?(Path.join(@root, &1)))

    File.write!(Path.join(tmp, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "split-parts", merge_floor: #{floor}]]
    """)

    for path <- files do
      File.mkdir_p!(Path.dirname(Path.join(tmp, path)))
      File.cp!(Path.join(@root, path), Path.join(tmp, path))
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: tmp)
    store = Gatehouse.Tests.Store.default(tmp)
    for path <- files, do: Gatehouse.Tests.Store.record_duration(store, path, :plain, ms)

    selection = %{
      tests: files,
      machine_global: MapSet.new(),
      ranks: Map.new(Enum.with_index(files), fn {path, rank} -> {path, rank} end),
      run: nil
    }

    for {_name, dir, args, _env} <-
          Gatehouse.Tests.Lanes.affected_lanes(Table, tmp, selection, cap: 20) do
      args |> Enum.filter(&String.ends_with?(&1, "_test.exs")) |> Enum.map(&Path.join(dir, &1))
    end
  end

  @tag subject: "testing/FR-1365/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "each part of a split file is its own item and the original is none", %{tmp_dir: tmp} do
    for split <- @splits do
      dir = Path.join(tmp, Path.basename(split.original, ".exs"))
      File.mkdir_p!(dir)
      items = planned_items(dir, split, 30, 60_000)

      assert Enum.sort(items) == Enum.sort(Enum.map(split.parts, &[&1])),
             "#{split.original}: items #{inspect(items)}"
    end
  end

  @tag subject: "testing/FR-1365/S3"
  test "each part keeps the original's async flag and its sync reason" do
    for split <- @splits, part <- split.parts do
      read = read_part(part)
      assert read.async == split.async, "#{part}: async #{read.async}, original #{split.async}"

      if split.sync,
        do: assert(read.sync == split.sync, "#{part}: sync reason #{inspect(read.sync)}")
    end
  end
end
