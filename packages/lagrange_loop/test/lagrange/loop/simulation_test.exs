defmodule Lagrange.Loop.SimulationTest do
  # protects: coding-loop/FR-307 the loop's simulation bounds each incident's spend, parks, prompts and live loops
  use Lagrange.Loop.Case, async: true

  @moduletag timeout: 300_000

  require Ash.Query

  import Lagrange.Loop.Stand.World

  alias Lagrange.Loop.Stand.World

  @one %{"c" => planned("status: approved\n", %{spec: nil})}

  defp short(loop), do: String.slice(loop.id, 0, 8)

  @tag scenario: "coding-loop/FR-307/S3"
  test "checker: a watch that starts a live change again fails naming the change and both loops",
       %{dir: dir} do
    w = step(stand_world(dir, @one, block: ["c"], watch: :every))
    assert [_] = Map.keys(w.blocked)

    error = assert_raise Lagrange.Loop.Stand.Failure, fn -> step(w) end
    assert [second, first] = loops(w.root)
    assert error.message =~ "after tick 2: change c has 2 live loops"
    assert error.message =~ short(first)
    assert error.message =~ short(second)
  end

  defp live!(w, change) do
    Ash.create!(
      Lagrange.Loop.Store.Loop,
      %{repo_root: w.root, changes: [change], base: "main", kind: "code"},
      action: :start
    )
  end

  @tag scenario: "coding-loop/FR-307/S3"
  test "checker: two live loops of one change fail, of two changes hold", %{dir: dir} do
    w = stand_world(dir, %{})
    live!(w, "a")
    live!(w, "b")
    assert World.check!(w, %{}) == :ok

    World.keyless!(%{repo_root: w.root, changes: ["a"], base: "main", kind: "code"})
    error = assert_raise Lagrange.Loop.Stand.Failure, fn -> World.check!(w, %{}) end
    assert error.message =~ "change a has 2 live loops"
  end

  @tag scenario: "coding-loop/FR-307/S3"
  test "checker: the tokens the scripted agents reported over the bound fail the tick", %{
    dir: dir
  } do
    w = stand_world(dir, @one, bound: 1000)
    error = assert_raise Lagrange.Loop.Stand.Failure, fn -> step(w) end

    assert error.message =~
             ~r/after tick 1: the coder reported \d+ tokens since the scenario began, over its bound 1000/
  end

  @parked %{
    "partial" => true,
    "done" => "nothing",
    "fragile" => "nothing",
    "next" => "nothing",
    "blocked" => "waits on a person"
  }

  # A scenario's world: park bound 1 unless the scenario states another.
  defp scenario(dir, changes, opts),
    do: stand_world(dir, changes, Keyword.put_new(opts, :parks, 1))

  # Change c of three tasks whose folder holds 2000 files of long paths: each
  # coder session's first prompt lists them, more than 224000 tokens.
  defp storm_of_parks(dir, note) do
    deep = String.duplicate("d", 245)

    files =
      Map.new(1..2000, fn n ->
        {"openspec/changes/c/#{deep}/#{String.pad_leading("#{n}", 250, "f")}", "x\n"}
      end)

    scenario(
      dir,
      %{
        "c" =>
          planned("status: approved\n", %{
            spec: nil,
            tasks: tasks(["1.1 One", "1.2 Two", "1.3 Three"]),
            files: files
          })
      },
      input_cap: 50_000,
      script: %{
        "c" =>
          for(
            n <- 1..3,
            do: %{write: %{"lib/c#{n}.ex" => "defmodule C#{n} do\nend\n"}, note: note}
          )
      }
    )
  end

  @tag scenario: "coding-loop/FR-307/S4"
  test "checker: a park storm fails naming the second park of the change", %{dir: dir} do
    w = storm_of_parks(Path.join(dir, "parks"), @parked)
    error = assert_raise Lagrange.Loop.Stand.Failure, fn -> steps(w, 3) end

    assert error.message =~
             ~r/change c parked \d+ times, over its park bound 1: park 2 is task 1\.2 \(waiting\)/
  end

  @tag scenario: "coding-loop/FR-307/S4"
  test "checker: with the parks removed, the oversized prompt fails naming its size", %{dir: dir} do
    w =
      storm_of_parks(dir, %{
        "done" => "did the task",
        "fragile" => "nothing",
        "next" => "the next task"
      })

    error = assert_raise Lagrange.Loop.Stand.Failure, fn -> steps(w, 3) end

    assert error.message =~
             ~r/a prompt of (\d+) tokens to change c is over the input cap of 50000 tokens/

    [_, size] = Regex.run(~r/a prompt of (\d+) tokens/, error.message)
    assert String.to_integer(size) >= 224_000
  end

  @session_tokens 220_000
  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"
  @openspec "[proposed_contract: \"proposed/contract.yaml\", validate: [\"true\"]]"

  # Every event of the world's loops, in order.
  defp all_events(w), do: Enum.flat_map(Enum.reverse(loops(w.root)), &events/1)

  # The storm's host: a loop that does not push, so nothing moves its local
  # `main` onto the mirror's.
  @tag scenario: "coding-loop/FR-307/S1"
  test "2026-11 plan storm: a plan over a stale local base converges within its bounds",
       %{dir: dir} do
    w =
      scenario(dir, %{"c" => unplanned("status: approved\n")},
        push: false,
        config: "plan_approval: :auto, #{@models}",
        repo: [openspec: @openspec],
        stale: 1350,
        bound: 2 * @session_tokens,
        input_cap: 50_000
      )

    refute git!(w.root, ["rev-parse", "main"]) == git!(w.mirror, ["rev-parse", "green"])
    w = steps(w, 10)

    assert Enum.any?(loops(w.root), &(&1.kind == "plan" and &1.outcome == :converged))
    refute Enum.any?(all_events(w), &(inspect(&1.data) =~ "generated/"))
  end

  # SCR-003: on main the stall guard ends the run before the spend breaker.
  @tag scenario: "coding-loop/FR-307/S2"
  test "2026-11 repeated failure: the same finding every turn stops within the change breaker",
       %{dir: dir} do
    change_spend = 2

    red =
      for n <- 1..60,
          do: %{write: %{"lib/c.ex" => "RED #{n}\n"}, calls: [%{input: 60_000, output: 1000}]}

    w =
      scenario(dir, @one,
        config: "change_spend: #{change_spend}",
        script: %{"c" => red},
        bound: change_spend * @session_tokens + @session_tokens
      )

    w = steps(w, 20)

    held =
      Lagrange.Loop.Store.Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(repo_root == ^w.root and target == "change:c")
      |> Ash.read!()

    assert [loop] = loops(w.root)
    assert held != [] or loop.outcome == :stalled
  end

  # The world of S1 with a converging plan and the fault kinds the world
  # supports, placed by `seed` over ticks 1 to 6.
  defp seeded(dir, seed, opts \\ []) do
    scenario(
      dir,
      %{"c" => unplanned("status: approved\n")},
      Keyword.merge(
        [
          push: false,
          config: "plan_approval: :auto, #{@models}",
          repo: [openspec: @openspec],
          stale: 20,
          bound: 2 * @session_tokens,
          input_cap: 50_000,
          seed: seed,
          faults: World.faults(),
          ticks: 1..6
        ],
        opts
      )
    )
  end

  @tag scenario: "coding-loop/FR-307/S5"
  test "seeded faults: one seed places the same faults at the same ticks", %{dir: dir} do
    assert World.schedule(7, World.faults(), 1..6) == World.schedule(7, World.faults(), 1..6)

    runs =
      for {name, seed} <- [a: 7, b: 7, c: 8],
          do: steps(seeded(Path.join(dir, "#{name}"), seed), 6)

    [a, b, _c] = runs
    assert a.applied == b.applied
    assert [{_tick, :move_main}] = a.applied

    w = seeded(Path.join(dir, "red"), 8, bound: 1)
    error = assert_raise Lagrange.Loop.Stand.Failure, fn -> steps(w, 6) end
    assert error.message =~ ~r/^seed=8 /
  end

  @storm Path.expand("../../fixtures/simulation/plan_storm.events.json", __DIR__)

  @tag scenario: "coding-loop/FR-307/S6"
  test "2026-11 plan storm replayed: its recorded turns spend under two sessions", %{dir: dir} do
    recorded =
      for %{"kind" => "turn"} = e <- JSON.decode!(File.read!(@storm)),
          reduce: 0,
          do: (sum -> sum + e["input"] + e["cache_creation"] + e["output"])

    assert recorded > 40 * @session_tokens

    w =
      scenario(dir, %{"c" => unplanned("status: approved\n")},
        push: false,
        config: "plan_approval: :auto, #{@models}",
        repo: [openspec: @openspec],
        stale: 100,
        bound: 2 * @session_tokens,
        input_cap: 50_000,
        replay: @storm
      )

    w = steps(w, 20)

    assert Enum.any?(loops(w.root), &(&1.kind == "plan" and &1.outcome == :converged))
    assert World.spent(w) < 2 * @session_tokens
  end
end
