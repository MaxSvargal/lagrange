defmodule Gatehouse.Tests.LanePartitionEnvTest do
  @moduledoc """
  A lane's `MIX_TEST_PARTITION` is the one its lane names, and unset for a
  lane that names none, never the value of the process that runs the lanes:
  a gate run inside another run's partitioned lane inherits that lane's
  partition. The lanes run in a child VM given an outer partition of its own.
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1419 - an unpartitioned lane runs with no partition of its own caller's

  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A `mix` that records the partition its lane sees.
  @stub """
  #!/bin/sh
  echo "${MIX_TEST_PARTITION:-unset}" >> "$RECORD"
  echo "1 test, 0 failures"
  """

  # Runs one unpartitioned lane, given the partition its env names or
  # "none", under a pool that admits it with 2 cases.
  @script ~S"""
  defmodule Unpinned do
    def base_lanes, do: [{"test", "app", [], []}]
    def split(_name), do: :single
  end

  [root, path, record, partition] = System.argv()
  Mix.start()

  :persistent_term.put({Gatehouse.Tests.Lanes, :budget, Unpinned}, %{
    units: 1,
    cases: 2,
    idle: 4,
    db_cases: nil,
    reason: "lanes 1"
  })

  Gatehouse.Config.put_scoped(:root, root)

  Gatehouse.Config.put_scoped(:env, %{
    "GATEHOUSE_TEST_PARTITIONS" => nil,
    "GATEHOUSE_TEST_CASES" => nil
  })

  own = if partition == "none", do: [], else: [{"MIX_TEST_PARTITION", partition}]

  lanes =
    for {name, dir, args, env} <- Gatehouse.Tests.Lanes.side_by_side_lanes(Unpinned, [], root),
        do: {name, dir, args, own ++ [{"PATH", path}, {"RECORD", record} | env]}

  pool =
    spawn(fn ->
      Stream.repeatedly(fn ->
        receive do
          {:take, lane, _cost, :sized, _scenarios, _settle} -> send(lane, {:slot, 2})
          {:take, lane, _cost, :sized} -> send(lane, {:slot, 2})
          {:status, from, ref} -> send(from, {ref, %{}})
          _other -> :ok
        end
      end)
      |> Stream.run()
    end)

  Gatehouse.Tests.Lanes.run(lanes, nil,
    root: root,
    table: Unpinned,
    compile: false,
    compile_lanes: false,
    metered: false,
    slots: pool
  )
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(root, "app"))
    File.write!(Path.join(bin, "mix"), @stub)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    script = Path.join(tmp, "lanes.exs")
    File.write!(script, @script)

    %{
      root: root,
      script: script,
      path: bin <> ":" <> System.get_env("PATH"),
      record: Path.join(tmp, "record")
    }
  end

  # The lanes of `script` run in a VM whose own `MIX_TEST_PARTITION` is 7.
  defp run(context, partition) do
    paths =
      [Path.dirname(:code.which(Lanes)), "..", "..", "*", "ebin"]
      |> Path.join()
      |> Path.wildcard()
      |> Enum.flat_map(&["-pa", &1])

    {out, status} =
      System.cmd(
        "elixir",
        paths ++ [context.script, context.root, context.path, context.record, partition],
        env: [{"MIX_TEST_PARTITION", "7"}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(context.record)
  end

  test "an unpartitioned lane does not see the partition of its caller", context do
    assert run(context, "none") == "unset\n"
  end

  test "a lane that names its partition runs with that one, not its caller's", context do
    assert run(context, "3") == "3\n"
  end
end
