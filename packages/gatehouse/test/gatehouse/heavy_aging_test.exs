defmodule Gatehouse.HeavyAgingTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1408, a heavy run kept back by the load is admitted within a bound

  import Gatehouse.HeavyQueueFixture

  alias Gatehouse.HeavyRun.Queue

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # 16 CPUs at 1.5 per CPU: a ceiling of 24, and runs aged after `starve` s.
  defp aging(dir, starve) do
    context = queue(dir)

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 0], heavy: [starve_after_s: #{inspect(starve)}]]\n"
    )

    %{context | env: context.env ++ [{"GATEHOUSE_SEAT_CPUS", "16"}]}
  end

  defp aged_path(context), do: Path.join(context.queue, "aged.json")

  defp await_load_wait(context, id, tries \\ 3_000) do
    case ticket(context, id)["load_wait_since"] do
      nil when tries > 0 ->
        Process.sleep(50)
        await_load_wait(context, id, tries - 1)

      nil ->
        flunk("the runner never marked the run kept back by the load")

      since ->
        since
    end
  end

  defp log(context, id), do: File.read!(Path.join(context.queue, "#{id}.log"))

  # The run is aged 10 s after its runner first finds the load over the
  # ceiling and admitted at 20 s: 15 s after the enqueue it is published and
  # not started.
  @aged_window 15_000

  describe "testing/FR-1408/S1" do
    @describetag scenario: "testing/FR-1408/S1"

    test "a starved head is admitted at the hard bound", %{tmp_dir: dir} do
      context = aging(dir, 10)
      load(context, 30)
      id = enqueue(context, "A")

      refute_started(@aged_window)
      assert %{"id" => ^id} = JSON.decode!(File.read!(aged_path(context)))

      release(assert_started("A"))
      assert log(context, id) =~ ~r/admitted over the ceiling after 2\d s: load 30, ceiling 24/
      refute File.exists?(aged_path(context))
    end

    test "a head the disk kept back under the ceiling says so", %{tmp_dir: dir} do
      context = aging(dir, 1)
      proc = Path.join(dir, "proc")
      File.mkdir_p!(Path.join(proc, "pressure"))

      File.write!(
        Path.join(proc, "pressure/io"),
        "full avg10=8.34 avg60=11.76 avg300=9 total=1\n"
      )

      context = %{context | env: context.env ++ [{"GATEHOUSE_PROC", proc}]}
      id = enqueue(context, "A")

      release(assert_started("A"))
      assert log(context, id) =~ "ceiling 24; kept back by io pressure 11.76 at or over 10.0"
    end
  end

  describe "testing/FR-1408/S2" do
    @describetag scenario: "testing/FR-1408/S2"

    test "the load falls while the run is aged", %{tmp_dir: dir} do
      context = aging(dir, 10)
      load(context, 30)
      id = enqueue(context, "A")

      refute_started(@aged_window)
      assert %{"id" => ^id, "load_wait_since" => since} = Queue.aged(context.dir)
      load(context, 20)

      release(assert_started("A"))
      admitted = ticket(context, id)["admitted"]
      assert div(admitted, 1_000_000) - since < 20
      refute log(context, id) =~ "over the ceiling"
      refute File.exists?(aged_path(context))
      assert Queue.aged(context.dir) == nil
    end
  end

  describe "testing/FR-1408/S4" do
    @describetag scenario: "testing/FR-1408/S4"

    test "a busy seat does not age a run", %{tmp_dir: dir} do
      context = aging(dir, 10)
      holder = enqueue(context, "H")
      socket = assert_started("H")

      load(context, 30)
      id = enqueue(context, "A")
      # Past the bound of 20 s with the seat held: not kept back by the load.
      refute_started(22_000)
      assert ticket(context, id)["waiting"]
      refute ticket(context, id)["load_wait_since"]
      refute File.exists?(aged_path(context))

      freed = System.os_time(:microsecond)
      release(socket)
      # The runner marks the time the ceiling keeps it back once the seat is free; a
      # `heavy wait` VM booted first can outlast the 20 s bound on a loaded host.
      since = await_load_wait(context, id)
      assert since >= freed
      refute_started(3_000)
      refute File.exists?(aged_path(context))
      assert ticket(context, id)["state"] == "queued"
      assert {_output, 0} = heavy(context, ["wait", holder])
    end
  end

  describe "testing/FR-1408/S5" do
    @describetag scenario: "testing/FR-1408/S5"

    test "status names the aged run", %{tmp_dir: dir} do
      context = aging(dir, 900)
      since = System.os_time(:microsecond) - 1000 * 1_000_000

      put_ticket(context, "queued", "prepush", 1000, %{
        "load_wait_since" => since,
        "starve_after_s" => 900,
        "waiting" => "load 25 over ceiling 24"
      })

      {status, 0} = heavy(context, ["status"])

      assert [_, aged, latest] =
               Regex.run(
                 ~r/waiting: load 25 over ceiling 24; aged (\d+) s, light work held, admitted at the latest in (\d+) s/,
                 status
               ),
             status

      assert String.to_integer(aged) in 1000..1030
      assert String.to_integer(aged) + String.to_integer(latest) == 1800
    end

    test "no aging with starve_after_s: nil", %{tmp_dir: dir} do
      context = aging(dir, nil)
      load(context, 30)
      id = enqueue(context, "A")
      refute_started(3_000)
      assert ticket(context, id)["waiting"]
      assert Map.has_key?(ticket(context, id), "starve_after_s")
      assert ticket(context, id)["starve_after_s"] == nil
    end
  end

  describe "Queue.aged/1" do
    test "a publication refreshed over 60 s ago is dropped", %{tmp_dir: dir} do
      queue = Path.join(dir, "gatehouse/queue-47047")
      File.mkdir_p!(queue)
      now = System.os_time(:second)

      write = fn ago ->
        File.write!(
          Path.join(queue, "aged.json"),
          JSON.encode!(%{"id" => "r7", "load_wait_since" => now - 1000, "refreshed" => now - ago})
        )
      end

      write.(5)
      assert %{"id" => "r7", "waited" => waited} = Queue.aged(dir)
      assert waited in 1000..1005

      write.(90)
      assert Queue.aged(dir) == nil
    end
  end
end
