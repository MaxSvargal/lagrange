defmodule Gatehouse.Tests.LanesParallelCompileTest do
  @moduledoc "`testing/FR-1330`: lane directories with their own build compile side by side."
  # protects: independent lane directories compile together, shared builds in turn, every failure named
  # Sync: node_global -- it swaps the node's Mix.shell.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 120_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A `mix` ahead on the lanes' PATH: `compile` logs its start and end, waits
  # the seconds the directory's `delay` file names, and fails when `fail` exists.
  setup %{tmp_dir: root} do
    bin = Path.join(root, "bin")
    File.mkdir_p!(bin)
    log = Path.join(root, "compiles.log")

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    [ "$1" = compile ] || exit 0
    name=$(basename "$PWD")
    echo "start $name" >> "$STUB_LOG"
    sleep "$(cat "$PWD/delay" 2>/dev/null || echo 0)"
    if [ -f "$PWD/fail" ]; then
      echo "end $name" >> "$STUB_LOG"
      echo "boom in $name"
      exit 1
    fi
    echo "end $name" >> "$STUB_LOG"
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    env = [
      {"MIX_ENV", "test"},
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"STUB_LOG", log}
    ]

    %{root: root, env: env, log: log}
  end

  defp dir(root, name, delay) do
    File.mkdir_p!(Path.join(root, name))
    File.write!(Path.join(root, "#{name}/delay"), "#{delay}\n")
    name
  end

  defp lane(name, env, extra \\ []), do: {name, name, [], env ++ extra}

  defp events(log) do
    log |> File.read!() |> String.split("\n", trim: true)
  end

  # The most compiles that were started and not yet ended at once.
  defp most_at_once(log) do
    {_, most} =
      Enum.reduce(events(log), {0, 0}, fn
        "start " <> _, {now, most} -> {now + 1, max(most, now + 1)}
        "end " <> _, {now, most} -> {now - 1, most}
      end)

    most
  end

  @tag scenario: "testing/FR-1330/S1"
  test "independent directories overlap", %{root: root, env: env, log: log} do
    lanes = for name <- ~w(a b c d), do: lane(dir(root, name, 2), env)

    assert :ok = Lanes.compile_lane_dirs(lanes, root, nil, 4)
    assert most_at_once(log) == 4
    assert length(events(log)) == 8
  end

  @tag scenario: "testing/FR-1330/S2"
  test "directories that share a build do not overlap", %{root: root, env: env, log: log} do
    shared = [{"MIX_BUILD_PATH", Path.join(root, "shared_build")}]
    lanes = for name <- ~w(a b), do: lane(dir(root, name, 1), env, shared)

    assert :ok = Lanes.compile_lane_dirs(lanes, root, nil, 4)

    assert events(log) == ["start a", "end a", "start b", "end b"]
  end

  @tag scenario: "testing/FR-1330/S3"
  test "the cap holds", %{root: root, env: env, log: log} do
    lanes = for name <- ~w(a b c d e f), do: lane(dir(root, name, 1), env)

    assert :ok = Lanes.compile_lane_dirs(lanes, root, nil, 2)

    assert most_at_once(log) == 2
    assert length(events(log)) == 12
  end

  @tag scenario: "testing/FR-1330/S4"
  test "every failure is named, in table order", %{root: root, env: env, log: log} do
    lanes =
      for {name, delay} <- [{"a", 2}, {"b", 0}, {"c", 0}], do: lane(dir(root, name, delay), env)

    File.write!(Path.join(root, "a/fail"), "")
    File.write!(Path.join(root, "c/fail"), "")

    error = assert_raise Mix.Error, fn -> Lanes.compile_lane_dirs(lanes, root, nil, 4) end

    message = Exception.message(error)
    assert message =~ "no lane started"
    assert message =~ "boom in a"
    assert message =~ "boom in c"
    refute message =~ "boom in b"

    # c failed first, a is named first: the lane table's order, not the finish order.
    assert {pos_a, _} = :binary.match(message, "boom in a")
    assert {pos_c, _} = :binary.match(message, "boom in c")
    assert pos_a < pos_c
    assert "end c" in events(log)
  end

  @tag scenario: "testing/FR-1330/S5"
  test "a directory compiles once for its lanes", %{root: root, env: env, log: log} do
    name = dir(root, "a", 0)
    lanes = [{"one", name, [], env}, {"two", name, ["test/other"], env}]

    assert :ok = Lanes.compile_lane_dirs(lanes, root, nil, 4)

    assert events(log) == ["start a", "end a"]
  end
end
