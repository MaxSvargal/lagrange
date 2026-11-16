defmodule Ops.Gates.GuardTest do
  @moduledoc "A gate run fails when the Mix project moves under a step (`testing/FR-1117`)."
  use ExUnit.Case, async: false

  defp pause(ms) do
    receive do
    after
      ms -> :ok
    end
  end

  @tag scenario: "testing/FR-1117/S1"
  test "FR-1117 S1 a reader sees another project while a dependency is entered in process" do
    root = Path.expand("../../..", __DIR__)
    dir = Path.join(root, "packages/gatehouse")
    guard = Ops.Gates.Guard.start()

    reader =
      Task.async(fn ->
        for _ <- 1..60 do
          pause(5)
          {Mix.Project.config()[:app], Path.basename(File.cwd!())}
        end
        |> Enum.uniq()
      end)

    pause(20)
    Mix.Project.in_project(:gatehouse, dir, fn _ -> pause(150) end)

    assert length(Task.await(reader)) > 1

    # `in_project` changes the directory before it pushes the project and pops
    # the project before it changes back, so a sample may also land on the
    # caller's project in the entered directory. Every state the guard reports
    # is in the entered directory, and the entered project is among them.
    seen = Ops.Gates.Guard.stop(guard)
    assert {Gatehouse.MixProject, dir} in seen
    assert Enum.uniq(for {_project, cwd} <- seen, do: cwd) == [dir]
  end

  @tag scenario: "testing/FR-1117/S2"
  test "FR-1117 S2 an alone step may change the project, and nothing else may" do
    dir = Path.join(Path.expand("../../..", __DIR__), "packages/gatehouse")
    guard = Ops.Gates.Guard.start()

    Ops.Gates.Guard.alone(fn ->
      Mix.Project.in_project(:gatehouse, dir, fn _ -> pause(50) end)
    end)

    assert Ops.Gates.Guard.stop(guard) == []
    assert Ops.Gates.classes()["layers"] == :alone
  end

  @tag scenario: "testing/FR-1117/S2"
  test "FR-1117 S2 an alone step ending between the sampler's reads is not reported" do
    home = File.cwd!()
    other = Path.join(Path.expand("../../..", __DIR__), "packages/gatehouse")
    guard = Ops.Gates.Guard.start()

    for _ <- 1..20_000 do
      Ops.Gates.Guard.alone(fn ->
        File.cd!(other)
        File.cd!(home)
        File.cd!(other)
        File.cd!(home)
      end)
    end

    assert Ops.Gates.Guard.stop(guard) == []
  end

  @tag scenario: "testing/FR-1117/S2"
  test "FR-1117 S2 parallel alone steps share the one counter created at start" do
    guard = Ops.Gates.Guard.start()
    counter = :persistent_term.get({Ops.Gates.Guard, :alone})

    1..50
    |> Task.async_stream(fn _ -> Ops.Gates.Guard.alone(fn -> pause(1) end) end)
    |> Stream.run()

    assert :persistent_term.get({Ops.Gates.Guard, :alone}) == counter
    assert :counters.get(counter, 1) == 0
    assert Ops.Gates.Guard.stop(guard) == []
  end

  @tag scenario: "testing/FR-1117/S2"
  test "an alone step run by itself, with no gate guarding it, runs" do
    counter = :persistent_term.get({Ops.Gates.Guard, :alone}, nil)
    :persistent_term.erase({Ops.Gates.Guard, :alone})

    try do
      assert Ops.Gates.Guard.alone(fn -> :ran end) == :ran
    after
      if counter, do: :persistent_term.put({Ops.Gates.Guard, :alone}, counter)
    end
  end
end
