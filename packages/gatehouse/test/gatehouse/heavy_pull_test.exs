defmodule Gatehouse.HeavyPullTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1350, an idle seat takes a remote queued run it finishes first under a lease;
  # deployment/FR-422, a claim, renewal or settle of a run in another state is refused and changes nothing

  import Gatehouse.HeavyQueueFixture
  import Gatehouse.HeavySeatsFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  defp greens(kind, seconds), do: for(_ <- 1..5, do: {kind, seconds, 0})

  # `mix gatehouse.heavy ARGS` on the remote seat with an empty stdin, as `ssh` gives it.
  defp remote_heavy(seats, args) do
    System.cmd(
      "sh",
      ["-c", ~S(exec "$0" "$@" < /dev/null), Path.join(seats.bin, "remote-heavy") | args],
      stderr_to_stdout: true
    )
  end

  defp file(context, id), do: File.read!(Path.join(context.queue, "#{id}.json"))

  # The lane commit, pushed to `server` as branch `lane` and fetched by the remote seat.
  defp pushed_lane(%{local: local, remote: remote}) do
    git(local.dir, ["push", "-q", "server", "HEAD:refs/heads/lane"])
    git(remote.dir, ["fetch", "-q", "server"])
    local.dir |> git(["rev-parse", "HEAD"]) |> String.trim()
  end

  describe "testing/FR-1350/S1" do
    @describetag scenario: "testing/FR-1350/S1"

    test "the idle local seat takes the remote queue head and settles it there", %{tmp_dir: dir} do
      %{local: local, remote: remote} = seats = two_seats(dir)
      sha = pushed_lane(seats)
      history(local, greens("prepush", 790))
      history(remote, greens("prepush", 2000))

      # Whole seconds around the running run's start and the pull's end: floor before, ceiling after.
      before = System.os_time(:second)
      put_ticket(remote, "running", "prepush", 0)

      id =
        put_ticket(remote, "queued", "prepush", 10, %{
          "branch" => "lane",
          "sha" => sha,
          "root" => remote.dir
        })

      puller = Task.async(fn -> heavy(local, ["pull"]) end)
      socket = assert_started("mix prepush")

      assert %{"state" => "claimed", "claimed_by" => "mac"} = ticket(remote, id)
      release(socket)
      {out, 0} = Task.await(puller, 120_000)
      later = div(System.os_time(:millisecond) + 999, 1000)

      # What is left of the running remote run, then 2000 s for this one: 4000 s less
      # the seconds the running run had held its seat when the pull read it.
      [_, there] = Regex.run(~r/pull #{id} prepush: 790 s here against (\d+) s on dev1/, out)
      assert String.to_integer(there) in (4000 - (later - before))..4000, out
      assert out =~ "pulled #{id}: exit 0", out
      assert %{"state" => "ended", "exit" => 0} = ticket(remote, id)
      assert log(remote, id) =~ "mix-out prepush", log(remote, id)

      passed = File.read!(Path.join(remote.dir, "_build/prepush.passed"))
      assert passed =~ ~r/^prepush\t#{sha}\t[0-9a-f]+\tfrom:mac$/m, passed
    end
  end

  describe "testing/FR-1350/S2" do
    @describetag scenario: "testing/FR-1350/S2"

    test "a lapsed lease returns the run to its first place and refuses the late settle",
         %{tmp_dir: dir} do
      %{remote: remote} = seats = two_seats(dir)
      # `status` relaunches the lapsed run; over the ceiling its runner waits, so
      # the run stays queued for the late settle instead of racing it to running.
      load(remote, 1000)
      put_ticket(remote, "running", "prepush", 0)
      lease = System.os_time(:second) - 360

      lapsed =
        put_ticket(remote, "claimed", "prepush", 400, %{"claimed_by" => "mac", "lease" => lease})

      later = put_ticket(remote, "queued", "prepush", 5)

      {status, 0} = remote_heavy(seats, ["status"])
      assert %{"state" => "queued", "lapsed_by" => "mac"} = ticket(remote, lapsed)

      [first, second] =
        Regex.scan(~r/^\s+\d+\.\s+(\S+)/m, status) |> Enum.map(&List.last/1) |> Enum.take(2)

      assert {first, second} == {lapsed, later}, status

      {out, code} = remote_heavy(seats, ["settle", lapsed, "--by", "mac", "--exit", "0"])
      assert code == 2, out
      assert out =~ "the lease of mac lapsed", out
      assert ticket(remote, lapsed)["state"] == "queued"
    end
  end

  describe "testing/FR-1350/S3" do
    @describetag scenario: "testing/FR-1350/S3"

    test "a slower local seat claims nothing", %{tmp_dir: dir} do
      %{local: local, remote: remote} = seats = two_seats(dir)
      sha = pushed_lane(seats)
      history(local, greens("prepush", 1500))
      history(remote, greens("prepush", 900))

      id = put_ticket(remote, "queued", "prepush", 10, %{"branch" => "lane", "sha" => sha})

      {out, 0} = heavy(local, ["pull"])

      refute out =~ "pulled", out
      assert ticket(remote, id)["state"] == "queued"
      refute_started(500)
    end
  end

  describe "deployment/FR-422/S3" do
    @describetag scenario: "deployment/FR-422/S3"

    test "claim, renew and settle of an ended run exit 2 naming its state", %{tmp_dir: dir} do
      %{remote: remote} = seats = two_seats(dir)
      ended = System.os_time(:microsecond)
      id = put_ticket(remote, "ended", "prepush", 60, %{"exit" => 0, "ended" => ended})
      before = file(remote, id)

      for args <- [
            ["claim", id, "--by", "mac"],
            ["renew", id, "--by", "mac"],
            ["settle", id, "--by", "mac", "--exit", "0"]
          ] do
        {out, code} = remote_heavy(seats, args)
        assert code == 2, "#{hd(args)}: #{out}"
        assert out =~ "run #{id} is ended", out
      end

      assert file(remote, id) == before
    end
  end
end
