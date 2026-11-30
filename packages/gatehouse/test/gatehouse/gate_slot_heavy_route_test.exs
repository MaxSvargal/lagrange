defmodule Gatehouse.GateSlotHeavyRouteTest do
  use ExUnit.Case, async: true

  # protects: gates/FR-069, a product's heavy gate alias goes through the heavy queue, follows its run, exits with its
  # status, runs on the seat the router picks, stays local naming a silent seat, and a remote pass counts at home

  import Gatehouse.HeavyQueueFixture
  import Gatehouse.HeavySeatsFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @source Path.expand("../../priv/mix/gate_slot.exs", __DIR__)

  setup %{tmp_dir: dir} do
    on_exit(fn -> System.cmd("pkill", ["-9", "-f", dir], stderr_to_stdout: true) end)
  end

  defp greens(kind, seconds), do: for(_ <- 1..5, do: {kind, seconds, 0})

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  defp run(local, code) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(local.dir)})
    #{code}
    """

    System.cmd("elixir", code_path() ++ ["-e", script],
      cd: local.dir,
      env: local.env,
      stderr_to_stdout: true
    )
  end

  # `mix prepush` of a product whose alias is the heavy gate alias.
  defp prepush(local) do
    Task.async(fn ->
      run(local, """
      Code.require_file(#{inspect(@source)})
      Gatehouse.GateSlot.alias("gatehouse.run prepush", heavy: true).([])
      """)
    end)
  end

  defp held(local, kind, elapsed) do
    id = enqueue(local, "H")
    socket = assert_started("H")
    ticket = ticket(local, id)
    admitted = System.os_time(:microsecond) - elapsed * 1_000_000
    ticket = Map.merge(ticket, %{"kind" => kind, "admitted" => admitted})
    File.write!(Path.join(local.queue, "#{id}.json"), JSON.encode!(ticket))
    socket
  end

  describe "gates/FR-069/S1" do
    @describetag scenario: "gates/FR-069/S1"

    test "an overloaded workstation sends its prepush", %{tmp_dir: dir} do
      %{local: local, remote: remote} = two_seats(dir)
      history(local, greens("prepush", 790) ++ greens("transport", 40))
      history(remote, greens("prepush", 1500))
      load(local, 500)
      File.write!(Path.join(dir, "remote-exit"), "3\n")

      {out, status} = prepush(local) |> Task.await(150_000)

      assert status == 3, out
      assert out =~ "-> dev1", out
      assert out =~ "remote-out prepush", out
      refute_started(500)
    end
  end

  describe "gates/FR-069/S2" do
    @describetag scenario: "gates/FR-069/S2"

    test "a held slot routes by finish time", %{tmp_dir: dir} do
      %{local: local, remote: remote} = two_seats(dir)

      history(
        local,
        greens("prepush", 780) ++ greens("step:sobelow", 1300) ++ greens("transport", 40)
      )

      history(remote, greens("prepush", 600))
      holder = held(local, "step:sobelow", 100)

      {out, status} = prepush(local) |> Task.await(150_000)

      assert status == 0, out
      assert out =~ "-> dev1", out
      refute_started(500)
      release(holder)
    end

    # testing/FR-1616: the seat with room takes the run although it would finish later.
    test "a held slot sends the run to the seat with room although it would finish later", %{
      tmp_dir: dir
    } do
      %{local: local, remote: remote} = two_seats(dir)
      history(local, greens("prepush", 780) ++ greens("step:sobelow", 1300))
      history(remote, greens("prepush", 6660))
      holder = held(local, "step:sobelow", 1200)

      {out, status} = prepush(local) |> Task.await(150_000)

      assert status == 0, out
      assert out =~ "-> dev1", out
      assert out =~ "dev1 6660 s", out
      refute_started(500)
      release(holder)
    end
  end

  describe "gates/FR-069/S3" do
    @describetag scenario: "gates/FR-069/S3"

    test "a silent seat keeps the run local", %{tmp_dir: dir} do
      %{local: local, remote: remote} = two_seats(dir, report_ms: 3000)
      history(local, greens("prepush", 790))
      history(remote, greens("prepush", 100))
      File.write!(Path.join(dir, "slow"), "")

      task = prepush(local)
      release(assert_started("mix prepush"))
      {out, status} = Task.await(task, 150_000)

      assert status == 0, out
      assert out =~ "dev1 not answering", out
      assert out =~ "-> local", out
    end
  end

  describe "gates/FR-069/S4" do
    @describetag scenario: "gates/FR-069/S4"

    test "a remote pass counts at home", %{tmp_dir: dir} do
      %{local: local, remote: remote} = two_seats(dir)
      history(local, greens("prepush", 790) ++ greens("transport", 40))
      history(remote, greens("prepush", 1500))
      load(local, 500)
      tree = local.dir |> git(["rev-parse", "HEAD^{tree}"]) |> String.trim()
      commit = local.dir |> git(["rev-parse", "HEAD"]) |> String.trim()
      File.write!(Path.join(dir, "remote-tree"), tree)

      {out, 0} = prepush(local) |> Task.await(150_000)
      assert out =~ "-> dev1", out

      assert {_, 0} =
               run(local, ~s|Mix.Tasks.Gatehouse.Passed.run(["prepush", "#{commit}"])|)
    end
  end
end
