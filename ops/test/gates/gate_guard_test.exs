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
    assert [{_project, ^dir}] = Ops.Gates.Guard.stop(guard)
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
end
