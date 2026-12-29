# protects: coding-loop/FR-589 a slot wait reads the pool size from the host profile before each try, so a raised size admits a waiting loop, a lowered one takes nothing above it, and an unreadable profile keeps the last size with one warning
defmodule Lagrange.Loop.SlotResizeTest do
  # Sync: node_global -- it captures the node's stderr
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{HostProfile, Slot}

  setup %{dir: dir} do
    checkout = Path.join(dir, "repo")
    File.mkdir_p!(checkout)
    file = Path.join(dir, "host.exs")
    File.write!(file, "[slots: 2]")
    {:ok, profile} = HostProfile.load(checkout, %{"LAGRANGE_LOOP_HOST" => file})
    {:ok, profile: profile, host_file: file, pool: HostProfile.pool(profile)}
  end

  defp hold!(pool, n, owner) do
    File.mkdir_p!(pool.dir)
    File.write!(Slot.path(pool, n) <> ".owner", owner)
  end

  # A sleep that runs `steps` in order, one per call, and counts the calls;
  # the clock advances by each sleep.
  defp paced(steps) do
    Process.put(:sleeps, 0)
    Process.put(:now, 0)

    sleep = fn ms ->
      n = Process.get(:sleeps)
      Process.put(:sleeps, n + 1)
      Process.put(:now, Process.get(:now) + ms)
      if step = Enum.at(steps, n), do: step.()
    end

    [sleep: sleep, clock: fn -> Process.get(:now) end, every_ms: 1_000]
  end

  defp reader(profile), do: [pool_now: fn -> HostProfile.current_pool(profile) end]

  @tag subject: "coding-loop/FR-589/S1"
  test "S1: a raised size admits a waiting loop at its next try", ctx do
    hold!(ctx.pool, 1, "a")
    hold!(ctx.pool, 2, "b")

    pace = paced([fn -> File.write!(ctx.host_file, "[slots: 3]") end])

    assert {:ok, slot} =
             Slot.wait(ctx.pool, "c", pace ++ reader(ctx.profile) ++ [deadline_ms: 10_000])

    assert slot == Slot.path(ctx.pool, 3)
    assert Process.get(:sleeps) == 1
    assert Slot.owner(Slot.path(ctx.pool, 1)) == "a"
    assert Slot.owner(Slot.path(ctx.pool, 2)) == "b"
  end

  @tag subject: "coding-loop/FR-589/S2"
  test "S2: a lowered size takes nothing above it and leaves the holders alone", ctx do
    File.write!(ctx.host_file, "[slots: 3]")

    {:ok, profile} =
      HostProfile.load(ctx.profile.checkout, %{"LAGRANGE_LOOP_HOST" => ctx.host_file})

    pool = HostProfile.pool(profile)
    for {n, owner} <- [{1, "a"}, {2, "b"}, {3, "c"}], do: hold!(pool, n, owner)
    File.write!(ctx.host_file, "[slots: 2]")

    pace =
      paced([
        fn -> Slot.return(Slot.path(pool, 3), "main") end,
        fn -> :ok end,
        fn -> Slot.return(Slot.path(pool, 2), "main") end
      ])

    assert {:ok, slot} = Slot.wait(pool, "d", pace ++ reader(profile) ++ [deadline_ms: 10_000])
    assert slot == Slot.path(pool, 2)
    assert Process.get(:sleeps) == 3
    assert Slot.owner(Slot.path(pool, 3)) == nil
    assert Slot.owner(Slot.path(pool, 1)) == "a"
  end

  @tag subject: "coding-loop/FR-589/S3"
  test "S3: an unreadable profile keeps the last size and warns once", ctx do
    hold!(ctx.pool, 1, "a")
    hold!(ctx.pool, 2, "b")
    File.write!(ctx.host_file, "[slots: ")

    pace = paced([])

    err =
      capture_io(:stderr, fn ->
        send(
          self(),
          {:result, Slot.wait(ctx.pool, "c", pace ++ reader(ctx.profile) ++ [deadline_ms: 3_000])}
        )
      end)

    assert_received {:result, {:error, :timeout}}
    assert Process.get(:sleeps) == 3
    assert [line] = err |> String.split("\n", trim: true) |> Enum.filter(&(&1 =~ "warning:"))
    assert String.starts_with?(line, "warning:")
    assert line =~ ctx.host_file
    assert line =~ "2 slots"
    assert Slot.owner(Slot.path(ctx.pool, 3)) == nil
    refute File.exists?(Slot.path(ctx.pool, 3) <> ".owner")
  end
end
