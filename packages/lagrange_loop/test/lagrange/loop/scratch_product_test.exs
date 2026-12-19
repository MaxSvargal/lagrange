defmodule Lagrange.Loop.ScratchProductTest do
  # protects: testing/FR-12192 the rehearsal's scratch product and scripted CLI run through the real Agent.Cli
  use Lagrange.Loop.Case, async: true

  @moduletag timeout: 900_000

  import Lagrange.Loop.Stand.World

  alias Lagrange.Loop.Agent.Cli
  alias Lagrange.Loop.Stand.{RhCli, ScratchProduct}

  @tag scenario: "testing/FR-12192/S1"
  test "the generator writes the same changes for a seed and others for another seed" do
    a = ScratchProduct.changes(7)
    assert a == ScratchProduct.changes(7)
    assert a != ScratchProduct.changes(8)
    assert map_size(a) == 8

    scripts =
      for {c, change} <- a,
          line <- String.split(change.files["rehearsal/#{c}/script"], "\n", trim: true),
          do: line |> String.split() |> Enum.at(2)

    assert Enum.sort(scripts) == ["commit", "fail", "fail"]
    assert Enum.all?(a, fn {_c, change} -> change.tasks =~ "- [ ] 1.3 " end)
  end

  defp request(root, change, opts \\ []) do
    %{
      prompt: "Role: coder\nChange: #{change}\nTasks: #{opts[:tasks] || "1.1"}\n",
      system: "",
      settings: "{}",
      cwd: root,
      model: [model: "haiku"],
      resume: opts[:resume],
      schema: opts[:schema] || %{"properties" => %{"done" => %{}}},
      env: [{"RH_TURN", change}],
      on_call: fn _context, _call -> :cont end
    }
  end

  @tag scenario: "testing/FR-12192/S2"
  test "rh-claude plays each task's script per change in parallel slots and probes each turn",
       %{dir: dir} do
    changes = ScratchProduct.changes(3, changes: 2, tasks: 1, script: %{})
    [a, b] = Enum.sort(Map.keys(changes))

    script = %{
      {a, "1.1"} => ["fail", "edit", "ask which store", "exit 1 Not logged in", "hang 30"],
      {b, "1.1"} => ["commit"]
    }

    changes = ScratchProduct.changes(3, changes: 2, tasks: 1, script: script)
    slot_a = repo!(Path.join(dir, "a"), changes)
    slot_b = repo!(Path.join(dir, "b"), changes)
    cli = RhCli.install!(Path.join(dir, "rh"))
    opts = [executable: cli, silent_ms: 1_000]

    first =
      [{slot_a, a}, {slot_b, b}]
      |> Enum.map(fn {root, c} -> Task.async(fn -> Cli.turn(request(root, c), opts) end) end)
      |> Task.await_many(30_000)

    assert match?([{:ok, _}, {:ok, _}], first),
           inspect({first, File.read(Path.join([dir, "rh", "stderr.log"]))})

    [{:ok, fail}, {:ok, commit}] = first

    [module] = Path.wildcard(Path.join(slot_a, "lib/rh/**/*.ex"))
    payload = Path.join([slot_a, "rehearsal", a, "1.1", Path.relative_to(module, slot_a)])
    assert File.read!(module) == File.read!(payload) <> "RED.missing()\n"
    assert fail.note["done"] =~ a

    assert commit.note["done"] =~ b
    assert git!(slot_b, ["log", "-1", "--format=%s"]) =~ "rh: #{b} 1.1"
    assert git!(slot_b, ["status", "--porcelain"]) == ""

    assert {:ok, _} = Cli.turn(request(slot_a, a, resume: fail.session_id), opts)
    assert File.read!(module) == File.read!(payload)

    assert {:ok, ask} = Cli.turn(request(slot_a, a), opts)
    assert ask.note["blocked"]["text"] == "which store"
    assert {:error, {:agent_exit, 1, _}} = Cli.turn(request(slot_a, a), opts)
    assert {:error, {:agent_silent, _, _}} = Cli.turn(request(slot_a, a), opts)

    review = request(slot_a, a, tasks: "none", schema: %{"properties" => %{"verdict" => %{}}})
    assert {:ok, %{note: %{"verdict" => "pass"}}} = Cli.turn(review, opts)

    probes = RhCli.probes(Path.join(dir, "rh"))
    assert map_size(probes) == 7
    assert probes["run-#{b}-1.1-coder-1.env"] =~ "pwd=#{slot_b}\n"
    assert probes["run-#{a}-1.1-coder-5.env"] =~ "RH_TURN=#{a}\n"
    assert probes["run-#{a}-none-reviewer-1.env"] =~ "GATEHOUSE_ACTOR=agent\n"
  end

  defp landed_tree(dir, seed) do
    changes = ScratchProduct.changes(seed)
    rh = Path.join(dir, "rh")
    w = stand_world(dir, changes, cli: RhCli.install!(rh), config: "lanes: 8")

    files =
      for {c, change} <- changes,
          {path, _body} <- change.files,
          String.starts_with?(path, "rehearsal/#{c}/1."),
          do: path |> Path.split() |> Enum.drop(3) |> Path.join()

    w =
      Enum.reduce_while(1..30, w, fn _, w ->
        w = step(w)

        if Enum.all?(files, &match?({:ok, _}, git(w.mirror, ["cat-file", "-e", "main:" <> &1]))),
          do: {:halt, w},
          else: {:cont, w}
      end)

    landed!(w, files)
    stop(w)
    {git!(w.mirror, ["rev-parse", "main^{tree}"]), RhCli.probes(rh), changes}
  end

  @tag scenario: "testing/FR-12192/S3"
  test "a world lands 8 changes through rh-claude on the real Agent.Cli to one tree per seed",
       %{dir: dir} do
    {tree, probes, changes} = landed_tree(Path.join(dir, "one"), 11)
    assert {^tree, _, _} = landed_tree(Path.join(dir, "two"), 11)

    for c <- Map.keys(changes),
        do: assert(Enum.any?(Map.keys(probes), &String.starts_with?(&1, "run-#{c}-1.1")))

    assert Enum.all?(probes, fn {_name, env} -> env =~ "GATEHOUSE_ACTOR=agent\n" end)
    refute Enum.any?(probes, fn {_name, env} -> env =~ ~r/^MIX_BUILD_ROOT=/m end)
  end
end
