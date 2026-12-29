defmodule Lagrange.Loop.LoadWaitLogTest do
  # protects: SCR-001 of admit-every-start-through-one-measured-room, a turn waiting in
  # load admission logs its reason each 5 minutes and holds no turn slot while it waits
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Loop.{Accounts, HostProfile, TurnSlots}

  # Tests beside this one log load waits too: this figure marks the lines of this file.
  @over %{load: 44.0, cores: 32, steal: 0.0, swapped: 7041}

  defp profile!(dir) do
    path = Path.join(dir, "loop_host.exs")

    File.write!(
      path,
      inspect(
        root: Path.join(dir, "host_root"),
        accounts: [[name: "one", dir: Path.join(dir, "one")]]
      )
    )

    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  # Holds a turn 20 min on a scripted clock that moves only when it sleeps; `look` is
  # called at each sleep. Returns the log.
  defp held_turn(profile, dir, look) do
    test = self()
    {:ok, clock} = Agent.start_link(fn -> 0 end)

    request = %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

    capture_log(fn ->
      Accounts.turn(request, fn _ -> flunk("a held turn ran") end,
        pool: Accounts.pool(profile),
        machine: {HostProfile.turns_dir(profile), 4},
        waiting: fn -> :ok end,
        limit_wait: 60,
        load_wait: 20 * 60,
        load_reader: fn -> @over end,
        clock: fn -> Agent.get(clock, & &1) end,
        sleep: fn ms ->
          look.()
          Agent.update(clock, &(&1 + ms))
        end,
        notify: &send(test, {:notify, &1})
      )
    end)
  end

  test "a turn held 20 min logs the reason each 5 min", %{dir: dir} do
    log = held_turn(profile!(dir), dir, fn -> :ok end)

    lines =
      Regex.scan(
        ~r/turn waiting (\d+) min in load admission, no turn slot taken: (.*7041 .*)/,
        log
      )

    assert Enum.map(lines, fn [_, min, _] -> min end) == ~w(0 5 10 15 20)
    assert Enum.all?(lines, fn [_, _, reason] -> reason =~ "7041 pages swapped out in 1 s" end)
    assert_received {:notify, {:load_waiting, _}}
    refute_received {:notify, {:load_waiting, _}}
  end

  test "a turn waiting in load admission holds no turn slot", %{dir: dir} do
    profile = profile!(dir)
    turns = HostProfile.turns_dir(profile)
    accounts = profile |> Accounts.pool() |> Enum.map(& &1.slots) |> Enum.filter(& &1)
    test = self()

    held_turn(profile, dir, fn ->
      send(test, {:slots, Enum.map([turns | accounts], &TurnSlots.count/1)})
    end)

    counts = for {:slots, counts} <- messages(), do: counts
    assert length(counts) == 240
    assert counts |> List.flatten() |> Enum.all?(&(&1 == 0))
  end

  defp messages do
    receive do
      message -> [message | messages()]
    after
      0 -> []
    end
  end
end
