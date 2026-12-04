defmodule Gatehouse.HeavyQueueTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1239, heavy runs queue first come, first served
  # guards: a queued run waiting forever on host seats its enqueuer unset: a user unit
  # starts in the user manager's environment, where a host's environment.d sets
  # GATEHOUSE_HOST_HEAVY_RUNS, so FR-1239/S2 hung at its second start in a host prepush

  import Gatehouse.HeavyQueueFixture
  import Gatehouse.HeavySeatsFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "testing/FR-1239/S1" do
    @describetag scenario: "testing/FR-1239/S1"

    test "runs queued behind a held seat start in the order they were enqueued", %{tmp_dir: dir} do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")

      for name <- ["A", "B", "C"], do: enqueue(context, name)
      refute_started()

      Enum.reduce(["A", "B", "C"], holder, fn name, previous ->
        release(previous)
        assert_started(name)
      end)
      |> release()
    end
  end

  describe "testing/FR-1239/S2" do
    @describetag scenario: "testing/FR-1239/S2"

    test "a run after another waits for it while a later run takes the free seat",
         %{tmp_dir: dir} do
      context = queue(dir, 2)
      p = enqueue(context, "P")
      predecessor = assert_started("P")

      r = enqueue(context, "R", [], ["--after", p])
      enqueue(context, "S")
      assert_started("S")

      # The admitter passes over the queue in order, so with S started it has
      # already passed R over: R waits on P, and no start of R is in the mailbox.
      assert %{"state" => "queued", "after" => ^p} = ticket(context, r)
      refute_received {:tcp, _, _}

      release(predecessor)
      assert_started("R")
    end

    test "a runner its user manager starts drops a host bound its enqueuer unset",
         %{tmp_dir: dir} do
      # The one host seat the manager's bound would name is held for good.
      {:ok, held} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, active: false)
      {:ok, host_seat} = :inet.port(held)

      context =
        dir
        |> queue()
        |> Map.update!(:env, &[{"GATEHOUSE_HOST_HEAVY_PORT", Integer.to_string(host_seat)} | &1])
        |> user_manager([{"GATEHOUSE_HOST_HEAVY_RUNS", "1"}])

      enqueue(context, "A")
      "A" |> assert_started() |> release()
    end
  end

  # A local seat that would take 3000 s and a remote seat `dev1` that takes 600 s.
  defp routing_seats(dir) do
    seats = two_seats(dir)
    history(seats.local, for(_ <- 1..5, do: {"prepush", 3000, 0}))
    history(seats.remote, for(_ <- 1..5, do: {"prepush", 600, 0}))
    seats
  end

  defp commit_file(repo, text) do
    File.write!(Path.join(repo, "f.txt"), text)
    git(repo, ["add", "-f", "f.txt"])
    git(repo, ["commit", "-q", "-m", "f"])
    String.trim(git(repo, ["rev-parse", "HEAD"]))
  end

  defp enqueue_prepush(local, sha, extra) do
    flags = ["--kind", "prepush", "--sha", sha, "--repo", local.dir | extra]
    enqueue_script(local, script(local, "L", hold: false), flags)
  end

  describe "testing/FR-1524/S1" do
    @describetag scenario: "testing/FR-1524/S1"

    test "a ticket naming a commit is packed at that commit, not the working tree",
         %{tmp_dir: dir} do
      %{local: local} = routing_seats(dir)
      sha = commit_file(local.dir, "committed\n")
      File.write!(Path.join(local.dir, "f.txt"), "the working tree's edit\n")

      id = enqueue_prepush(local, sha, [])
      {out, status} = heavy(local, ["wait", id])

      assert status == 0, out
      assert ticket(local, id)["seat"] == "dev1", out
      refute log(local, id) =~ "L-out"
      bundle = Path.join(dir, "received.bundle")
      [head | _] = bundle |> then(&git(local.dir, ["bundle", "list-heads", &1])) |> String.split()
      assert head == sha
    end
  end

  describe "testing/FR-1524/S2" do
    @describetag scenario: "testing/FR-1524/S2"

    setup %{tmp_dir: dir} do
      seats = routing_seats(dir)
      sha = commit_file(seats.local.dir, "held\n")
      git(seats.local.dir, ["push", "-q", "server", "HEAD:main"])
      hook = Path.join(dir, "hook.sh")
      File.write!(hook, "#!/bin/sh\necho \"$*\" >> #{dir}/hook\n")
      File.chmod!(hook, 0o755)
      %{local: seats.local, sha: sha, hook: hook}
    end

    test "a commit the seat holds is sent by name and the end hook runs",
         %{tmp_dir: dir, local: local, sha: sha, hook: hook} do
      id = enqueue_prepush(local, sha, ["--end-hook", "#{hook} --routed abc"])
      {out, status} = heavy(local, ["wait", id])

      assert status == 0, out

      assert File.read!(Path.join(dir, "ssh-calls")) =~
               "lagrange-lane-gate dev1 prepush --grant=person --commit=#{sha}"

      assert File.read!(Path.join(dir, "received.bundle")) == ""

      assert File.read!(Path.join(dir, "hook")) ==
               "--routed abc dev1 0 #{Path.join(local.queue, id <> ".log")}\n"
    end

    test "the end hook runs with a red exit too",
         %{tmp_dir: dir, local: local, sha: sha, hook: hook} do
      File.write!(Path.join(dir, "remote-exit"), "1\n")
      id = enqueue_prepush(local, sha, ["--end-hook", "#{hook} --routed abc"])
      {_out, 1} = heavy(local, ["wait", id])

      assert File.read!(Path.join(dir, "hook")) =~ "--routed abc dev1 1 "
    end
  end

  describe "testing/FR-1239/S3" do
    @describetag scenario: "testing/FR-1239/S3"

    test "an unknown predecessor is refused and nothing is queued", %{tmp_dir: dir} do
      context = queue(dir)

      {output, status} = heavy(context, ["enqueue", "--after", "zz", "--", "mix", "prepush"])

      assert status != 0
      assert output =~ "zz"
      assert Path.wildcard(Path.join(context.queue, "*.json")) == []
    end
  end

  # protects: a landing check never waits behind lane runs in the heavy queue: a run of
  # GATEHOUSE_HEAVY_CLASS=land heads the queue before older lane runs and takes a free
  # seat over the load ceiling, while the lane run stays kept back by the load
  describe "a landing run" do
    defp landing(context),
      do: %{context | env: context.env ++ [{"GATEHOUSE_HEAVY_CLASS", "land"}]}

    test "starts before lane runs enqueued earlier", %{tmp_dir: dir} do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")

      enqueue(context, "A")
      enqueue(landing(context), "L")
      refute_started()

      release(holder)
      landed = assert_started("L")
      release(landed)
      release(assert_started("A"))
    end

    test "takes a free seat over the ceiling while a lane run waits on the load",
         %{tmp_dir: dir} do
      context = queue(dir)
      context = %{context | env: context.env ++ [{"GATEHOUSE_SEAT_CPUS", "16"}]}
      load(context, 30)

      lane = enqueue(context, "A")
      land = enqueue(landing(context), "L")

      release(assert_started("L"))

      assert File.read!(Path.join(context.queue, "#{land}.log")) =~
               "admitted over the ceiling as a land run: load 30, ceiling 24"

      refute_started()

      assert %{"state" => "queued", "waiting" => "load 30 over ceiling 24"} =
               ticket(context, lane)
    end
  end
end
