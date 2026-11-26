defmodule Gatehouse.SplitPartsTest do
  @moduledoc """
  The parts of a split long-pole test file hold every test of the original once
  (`testing/FR-1365`).
  """
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{Lanes, Store}
  # protects: testing/FR-1365 - the parts of a split test file hold every test of the
  # original under the same name, once, and a sync part keeps its sync reason

  @packages Path.expand("../../..", __DIR__)
  @floor 30
  @timed_ms 40_000

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes,
      do: [{"gatehouse", "gatehouse", [], []}, {"lagrange_host", "lagrange_host", [], []}]

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2
  end

  @originals [
    %{
      dir: "gatehouse/test/gatehouse",
      parts: ~w(githooks_commit_gate_record_test githooks_commit_gate_standing_test
                githooks_commit_gate_tree_test),
      async: true,
      names: [
        "a red step refuses the commit and records the red verdict",
        "a green commit is made and records an ok verdict on its tree",
        "a verdict that stands on the staged tree runs no step",
        "a red verdict that stands on the staged tree refuses the commit",
        "an unstaged edit does not reach the verdict",
        "a commit with no actor runs no step"
      ]
    },
    %{
      dir: "lagrange_host/test",
      parts:
        ~w(host_probe_loop_rows_test host_probe_loop_accounts_test host_probe_loop_units_test),
      async: false,
      names: [
        "a ready host prints one ok object per account and item and succeeds",
        "a missing tool names the loop owner, the tool and the pin",
        "each Claude account is asked once with its directory, and a signed-out one names its sign-in",
        "a low watch limit and a bwrap that cannot create a namespace fail with the numbers",
        "the floor is the role's value from the declaration, not a constant",
        "docker that does not answer and a named test server",
        "docker that is not rootless",
        "a pool account that is the sign-in of another user is asked as that user alone",
        "socat, buildx for the rootless engine and the phx_new archive are read back",
        "the phx_new archive is read from the account's own Mix home, not the toolchain's",
        "buildx is read with the account's own engine socket",
        "the script reaches the account as a plain argument, with no login shell to expand it",
        "an active unit is ok and is read under the checkout's unit name",
        "an inactive unit warns without watch and fails with it",
        "a missing stamp and a stamp older than the lock file or profile warn, a current one is ok",
        "single-line JSON in settings and the plugin list resolves the skill",
        "the skill from a local copy or an installed enabled plugin is ok, anything else fails",
        "a row with assets starts the installed browser once, and a host without one is not asked",
        "a browser that lacks a shared library fails naming it, with the converge as the next step"
      ]
    },
    %{
      dir: "lagrange_host/test",
      parts: ~w(loop_host_unit_restart_moved_test loop_host_unit_restart_quiet_test),
      async: true,
      names: [
        "a moved checkout restarts the running unit once, after a daemon-reload",
        "a setup that ran restarts the running unit",
        "a stopped unit is enabled and never restarted",
        "a quiet converge touches nothing",
        "a check run restarts nothing",
        "a failed restart is named and does not fail the converge"
      ]
    }
  ]

  defp path(original, part), do: Path.join([@packages, original.dir, part <> ".exs"])

  defp test_names(file) do
    {_, names} =
      file
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:test, _, [name | _]} = node, acc when is_binary(name) -> {node, [name | acc]}
        node, acc -> {node, acc}
      end)

    names
  end

  @tag scenario: "testing/FR-1365/S1"
  test "the parts hold every test of the original, each in exactly one part" do
    for original <- @originals do
      held = Enum.flat_map(original.parts, &test_names(path(original, &1)))
      assert Enum.sort(held) == Enum.sort(original.names)
    end
  end

  @tag scenario: "testing/FR-1365/S3"
  test "a part keeps the original's async flag, and a sync part says why" do
    for original <- @originals, part <- original.parts do
      source = File.read!(path(original, part))

      assert source =~ "use ExUnit.Case, async: #{original.async}", part

      if original.async,
        do: :ok,
        else: assert(source =~ "# Sync: cwd -- the task reads the declaration", part)
    end
  end

  defp items(tmp, files, floor) do
    dir = Path.join(tmp, "proj")
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "split-parts-passes", merge_floor: #{floor}]]
    """)

    for path <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))

      File.write!(
        Path.join(dir, path),
        ~s(defmodule T do\n  use ExUnit.Case\n  test "t" do\n    :ok\n  end\nend\n)
      )
    end

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
    store = Store.default(dir)
    for file <- files, do: Store.record_duration(store, file, :plain, @timed_ms)

    selection = %{
      tests: files,
      machine_global: MapSet.new(),
      ranks: Map.new(Enum.with_index(files), fn {f, i} -> {f, i} end),
      run: nil
    }

    dir
    |> then(&Lanes.affected_lanes(Table, &1, selection, cap: 20))
    |> Enum.map(fn {_name, _dir, args, _env} ->
      Enum.filter(args, &String.ends_with?(&1, "_test.exs"))
    end)
  end

  @tag scenario: "testing/FR-1365/S2"
  test "each part is its own item above the floor, and the original is not an item", %{
    tmp_dir: tmp
  } do
    files = for o <- @originals, p <- o.parts, do: o.dir <> "/" <> p <> ".exs"

    items = items(tmp, files, @floor)
    assert Enum.all?(items, &match?([_], &1))
    listed = List.flatten(items)

    expected =
      Enum.map(files, fn file -> file |> Path.split() |> tl() |> Path.join() end)

    assert Enum.sort(listed) == Enum.sort(expected)
    refute Enum.any?(listed, &(&1 =~ ~r/(commit_gate|probe_loop|unit_restart)_test\.exs/))
  end
end
