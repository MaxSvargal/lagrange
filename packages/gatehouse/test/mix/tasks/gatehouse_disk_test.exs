defmodule Mix.Tasks.GatehouseDiskTest do
  @moduledoc "`testing/FR-1057/S6`: `mix gatehouse.disk` answers the floor's question."
  # Sync: the reading is an override every reader shares.
  use ExUnit.Case, async: false

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Disk

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  setup %{tmp_dir: dir} do
    Config.put_override(:disk_floor_env, :unset)
    Config.put_override(:root, dir)
    Config.put_override(:disk_free_bytes, 3 * @gib)

    on_exit(fn ->
      Config.delete_override(:root)
      Config.delete_override(:disk_free_bytes)
      Config.delete_override(:disk_floor_env)
    end)
  end

  @tag scenario: "testing/FR-1057/S6"
  test "handback has room at 3 GiB, prepush does not" do
    Disk.run(["handback"])
    assert_received {:mix_shell, :info, ["disk: ok, 3 GiB free, floor 2 GiB"]}

    assert catch_exit(Disk.run(["prepush"])) == {:shutdown, 75}
    assert_received {:mix_shell, :error, ["environment: disk," <> _ = line]}
    assert line =~ "3 GiB free"
    assert line =~ "8 GiB"
    assert line =~ "mix gatehouse.lanes.prune --dry-run"
  end

  test "a kind it does not know is a usage error" do
    assert_raise Mix.Error, ~r/usage: mix gatehouse.disk/, fn -> Disk.run(["nightly"]) end
  end
end
