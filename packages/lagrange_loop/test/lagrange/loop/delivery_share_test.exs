defmodule Lagrange.Loop.DeliveryShareTest do
  # protects: coding-loop/FR-733 a watch runs no more deliveries at once than
  # the host profile's `answers` (4 where it sets none), oldest answer first,
  # counts one live while its unit runs whatever its run's state, and status
  # names the answers that wait for a slot; coding-loop/FR-12466 an answer and a
  # loop start by one reading of the host's memory, the answer first;
  # coding-loop/FR-12465 a unit that outgrew the host's floor is an inbox item.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, HostProfile, Inbox, Limits, Status}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @starts """
  d=$(dirname "$0")
  while [ $# -gt 0 ]; do
    if [ "$1" = "--unit" ]; then echo "$2" >> "$d/live"; echo "$2" >> "$d/started"; fi
    shift
  done
  """

  # Answers the version probe, a unit's ActiveState and the list of active
  # units from the `live` file.
  @manager """
  d=$(dirname "$0")
  case "$*" in
    *Version*) echo 255 ;;
    *ActiveState*)
      for u in "$@"; do :; done
      if grep -qx "$u" "$d/live" 2>/dev/null; then echo active; else echo inactive; fi ;;
    *list-units*lagrange-answer-*)
      sed 's/$/.service loaded active running answer/' "$d/live" 2>/dev/null ;;
    *) : ;;
  esac
  """

  defp fakes(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- [{"systemd-run", @starts}, {"systemctl", @manager}] do
      path = Path.join(bin, name)
      File.write!(path, "#!/bin/sh\n" <> body)
      File.chmod!(path, 0o755)
    end

    bin
  end

  defp lines(bin, name) do
    case File.read(Path.join(bin, name)) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp profile(root, dir, body) do
    file = Path.join(dir, "loop_host.exs")
    File.write!(file, body)
    {:ok, profile} = HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => file})
    profile
  end

  defp decided!(root, n) do
    name = "c#{n}"
    loop = Ash.create!(Loop, %{repo_root: root, changes: [name], base: "main"}, action: :start)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)

    run =
      TaskRun
      |> Ash.create!(
        %{loop_id: loop.id, repo_root: root, change: name, task: "1.1", branch: "loop/#{name}"},
        action: :start
      )
      |> Ash.update!(%{ask: "which table holds the rows of #{name}?"}, action: :park)

    {:ok, :decided, _} =
      Decide.decide(root, {:run, run.id}, "go on", person: "ann", surface: "cli")

    run
  end

  defp unit(run), do: "lagrange-answer-" <> String.slice(run.id, 0, 8)

  defp unit_ends(bin, run) do
    left = lines(bin, "live") -- [unit(run)]
    File.write!(Path.join(bin, "live"), Enum.map_join(left, "", &(&1 <> "\n")))
  end

  # A delivery that ended with a result leaves its run converged and its item closed.
  defp delivered!(run),
    do: run.id |> then(&Ash.get!(TaskRun, &1)) |> resumed() |> Ash.update!(%{}, action: :converge)

  defp resumed(run), do: Ash.update!(run, %{}, action: :resume)

  defp path(bin), do: bin <> ":" <> System.get_env("PATH", "")

  defp unit_tick(root, bin, profile),
    do: tick(root, start: :unit, path: path(bin), profile: profile)

  defp waits(root, bin, profile) do
    LagrangeTestKit.Env.with_env(%{"PATH" => path(bin)})
    report = Status.report(root, profile)

    case Regex.run(~r/^(\d+) answers wait for a delivery slot$/m, report) do
      [_, n] -> String.to_integer(n)
      nil -> 0
    end
  end

  @tag scenario: "coding-loop/FR-733/S1"
  test "a burst of answers runs in shares, the oldest first", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    Limits.set_turns(16)
    profile = profile(root, dir, "[answers: 2]")
    [a, b, c, d, e] = for n <- 1..5, do: decided!(root, n)

    unit_tick(root, bin, profile)

    assert lines(bin, "started") == [unit(a), unit(b)]
    assert waits(root, bin, profile) == 3

    unit_tick(root, bin, profile)
    assert lines(bin, "started") == [unit(a), unit(b)]

    unit_ends(bin, a)
    delivered!(a)
    unit_tick(root, bin, profile)

    assert lines(bin, "started") == [unit(a), unit(b), unit(c)]
    assert waits(root, bin, profile) == 2
    assert Enum.map([d, e], &Ash.get!(TaskRun, &1.id).state) == [:waiting, :waiting]
  end

  @tag scenario: "coding-loop/FR-733/S1"
  test "a delivery whose run closed counts while its unit runs", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    Limits.set_turns(16)
    profile = profile(root, dir, "[answers: 2]")
    [a, b, c] = for n <- 1..3, do: decided!(root, n)
    unit_tick(root, bin, profile)

    delivered!(a)
    unit_tick(root, bin, profile)
    unit_tick(root, bin, profile)

    assert lines(bin, "started") == [unit(a), unit(b)]
    assert waits(root, bin, profile) == 1

    unit_ends(bin, a)
    unit_tick(root, bin, profile)
    assert lines(bin, "started") == [unit(a), unit(b), unit(c)]
  end

  @tag scenario: "coding-loop/FR-733/S1"
  test "another repository's delivery takes none of this watch's share", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    Limits.set_turns(16)
    profile = profile(root, dir, "[answers: 1]")
    File.write!(Path.join(bin, "live"), "lagrange-answer-0a0a0a0a\n")

    Ash.create!(
      Event,
      %{
        repo_root: "/elsewhere",
        kind: "delivery_started",
        data: %{"owner" => "lagrange-answer-0a0a0a0a"}
      },
      action: :record
    )

    a = decided!(root, 1)
    unit_tick(root, bin, profile)

    assert lines(bin, "started") == [unit(a)]
  end

  @tag scenario: "coding-loop/FR-733/S2"
  test "a profile without answers runs four", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    Limits.set_turns(16)
    profile = profile(root, dir, "[]")
    runs = for n <- 1..6, do: decided!(root, n)

    unit_tick(root, bin, profile)

    assert lines(bin, "started") == runs |> Enum.take(4) |> Enum.map(&unit/1)
    assert waits(root, bin, profile) == 2
  end

  @tag scenario: "coding-loop/FR-733/S2"
  test "answers is a positive integer", %{dir: dir} do
    root = repo!(dir, %{})
    assert profile(root, dir, "[answers: 6]").answers == 6
    assert profile(root, dir, "[]").answers == 4

    file = Path.join(dir, "loop_host.exs")
    File.write!(file, "[answers: 0]")

    assert {:error, reason} = HostProfile.load(root, %{"LAGRANGE_LOOP_HOST" => file})
    assert reason =~ "sets `answers` to 0, expected a positive integer"
  end

  # {MemAvailable MB, starts the run slice has memory for, answers started, loops started} of a
  # tick with 2 due answers and a ready change, 16 turns free
  @paid [
    {8191, 9, 0, 0},
    {30_000, 0, 0, 0},
    {30_000, 1, 1, 0},
    {30_000, 2, 2, 0},
    {30_000, 3, 2, 1}
  ]

  @tag scenario: "coding-loop/FR-12466/S1"
  test "the host's memory pays for the answers first, then for the loops", %{dir: dir} do
    Limits.set_turns(16)

    for {{available, fits, answers, loops} = row, n} <- Enum.with_index(@paid) do
      dir = Path.join(dir, "#{n}")
      root = repo!(dir, %{"r" => planned()})
      bin = fakes(dir)
      meminfo = Path.join(dir, "meminfo")
      File.write!(meminfo, "MemAvailable:   #{available * 1024} kB\n")
      for i <- 1..2, do: decided!(root, i)

      tick(root,
        start: :unit,
        path: path(bin),
        meminfo: meminfo,
        group: %{
          name: "lagrange-runs.slice",
          room_mb: 4000 + 2000 * fits,
          limit_mb: 40_000,
          swap_mb: 0,
          mem_some: 0.0,
          due_mb: 0,
          turn_mb: 2000
        }
      )

      {started, others} =
        bin |> lines("started") |> Enum.split_with(&String.starts_with?(&1, "lagrange-answer-"))

      assert {row, length(started), length(others)} == {row, answers, loops}
    end
  end

  @tag scenario: "coding-loop/FR-12465/S1"
  test "a unit that outgrew the floor is one inbox item until it shrinks", %{dir: dir} do
    root = repo!(dir, %{})
    bin = fakes(dir)
    a = decided!(root, 1)
    unit_tick(root, bin, nil)
    assert lines(bin, "started") == [unit(a)]

    items = fn units ->
      group = %{
        name: "lagrange-runs.slice",
        room_mb: 0,
        limit_mb: 40_000,
        swap_mb: 0,
        mem_some: 0.0,
        due_mb: 0,
        turn_mb: 2000,
        units: units
      }

      tick(root, start: :unit, path: path(bin), group: group)
      for %{kind: "unit_memory"} = item <- Inbox.items(root), do: {item.key, item.data["mb"]}
    end

    assert items.([{unit(a), 8192}, {"lane-x", 9000}, {"lagrange-answer-0a0a0a0a", 9000}]) == []
    assert items.([{unit(a), 8193}]) == [{"unit_memory:" <> unit(a), 8193}]
    assert items.([{unit(a), 28_545}]) |> length() == 1
    assert items.([{unit(a), 100}]) == []
  end
end
