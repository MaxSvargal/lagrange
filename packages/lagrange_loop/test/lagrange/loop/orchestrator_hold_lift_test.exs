defmodule Lagrange.Loop.OrchestratorHoldLiftTest do
  # protects: coding-loop/FR-1896 an orchestrator's hold names its lift
  # condition; a person's hold needs none.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  require Ash.Query

  alias Lagrange.Loop.Status
  alias Lagrange.Loop.Store.Hold

  defp fixture(dir) do
    root = repo!(dir, %{"alpha" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp active(root) do
    Hold |> Ash.Query.for_read(:active) |> Ash.Query.filter(repo_root == ^root) |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-1896/S1"
  test "an orchestrator pause with no lift condition is refused", %{dir: dir} do
    root = fixture(dir)

    for args <- [
          ~w(pause --change alpha --by orchestrator --reason load),
          ~w(pause --by orchestrator --reason load),
          ~w(pause --unprioritized --by orchestrator),
          ["pause", "--change", "alpha", "--by", "orchestrator", "--lift", "  "]
        ] do
      error = assert_raise Mix.Error, fn -> loop!(root, args) end
      assert error.message =~ "--lift"
      assert error.message =~ "--until-event"
      assert active(root) == [], "a hold stands after #{Enum.join(args, " ")}"
    end
  end

  @tag scenario: "coding-loop/FR-1896/S2"
  test "the lift text is kept and shown", %{dir: dir} do
    root = fixture(dir)

    out =
      loop!(root, [
        "pause",
        "--change",
        "alpha",
        "--by",
        "orchestrator",
        "--lift",
        "load below 32"
      ])

    assert out =~ "load below 32"
    assert [%{target: "change:alpha", lifts: "load below 32"}] = active(root)

    [line] = String.split(Status.report(root), "\n") |> Enum.filter(&(&1 =~ "change:alpha"))
    assert line =~ "load below 32"
    refute line =~ "mix lagrange.loop load below 32"
  end

  @tag scenario: "coding-loop/FR-1896/S3"
  test "a person's pause needs none", %{dir: dir} do
    root = fixture(dir)

    assert loop!(root, ~w(pause --change alpha --by person)) =~ "held until"
    assert [%{target: "change:alpha", by: "person"}] = active(root)

    loop!(root, ~w(pause))
    assert Enum.any?(active(root), &(&1.target == "all"))
  end
end
