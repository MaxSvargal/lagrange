defmodule Gatehouse.DiskFloorTest do
  @moduledoc "`testing/FR-1057` S1 to S4: a prepush below its disk floor starts no step."
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mib 1024 * 1024
  @gib 1024 * @mib

  defmodule Gate do
    @moduledoc false
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "marker",
          run: fn _ ->
            File.write!(Path.join(Gatehouse.Config.root(), "marker"), "")
            if pid = Application.get_env(:gatehouse, :disk_floor_probe), do: send(pid, :ran)
            :ok
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.heavy_port()

    Config.put_scoped(:heavy_port, port)
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})

    {:ok, dir: dir}
  end

  defp prepush(opts), do: Gates.main(:prepush, [gates: Gate], opts)
  defp ran?(dir), do: File.exists?(Path.join(dir, "marker"))

  defp ledger_rows(dir) do
    case File.read(Gatehouse.Catches.path(dir)) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  @tag scenario: "testing/FR-1057/S1"
  test "below the floor it exits 75 with the environment line and starts no step", %{dir: dir} do
    assert catch_exit(prepush(free: 121 * @mib)) == {:shutdown, 75}

    assert_received {:mix_shell, :error, [line]}
    assert line =~ "environment:"
    assert line =~ "121 MiB"
    assert line =~ "8 GiB"
    assert line =~ "mix gatehouse.lanes.prune --dry-run"
    refute ran?(dir)
    refute File.exists?(Path.join(dir, "_build/prepush.passed"))
    assert ledger_rows(dir) == []
  end

  @tag scenario: "testing/FR-1057/S1"
  test "the check reads the room inside the heavy lock, not while it queues" do
    test = self()

    reading = fn ->
      send(test, {:held, :gen_tcp.listen(Config.override(:heavy_port), ip: {127, 0, 0, 1})})
      40 * @gib
    end

    prepush(free: reading)
    assert_received {:held, {:error, :eaddrinuse}}
  end

  @tag scenario: "testing/FR-1057/S2"
  test "above the floor the steps run", %{dir: dir} do
    prepush(free: 40 * @gib)
    assert ran?(dir)
  end

  @tag scenario: "testing/FR-1057/S3"
  test "the environment's floor wins over the configuration's", %{dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), "[budget: [disk_floor_mb: 12288]]")
    Config.put_scoped(:disk_floor_env, "1024")

    prepush(free: 3 * @gib)
    assert ran?(dir)

    Config.put_scoped(:disk_floor_env, :unset)
    File.rm!(Path.join(dir, "marker"))

    assert catch_exit(prepush(free: 3 * @gib)) == {:shutdown, 75}
    assert_received {:mix_shell, :error, [line]}
    assert line =~ "12 GiB"
    refute ran?(dir)
  end

  @tag scenario: "testing/FR-1057/S4"
  test "free space that cannot be read runs the steps and says so once", %{dir: dir} do
    prepush(free: :unreadable)

    assert ran?(dir)
    assert_received {:mix_shell, :info, ["disk: not checked" <> _]}
    refute_received {:mix_shell, :info, ["disk: not checked" <> _]}
  end
end
