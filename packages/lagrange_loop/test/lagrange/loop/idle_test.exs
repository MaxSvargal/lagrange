# protects: coding-loop/FR-025 an idle watch sends one digest per base commit
defmodule Lagrange.Loop.IdleTest do
  use Lagrange.Loop.Case, async: false

  defp fixture(dir) do
    log = Path.join(dir, "on_wait.log")

    root =
      repo!(
        dir,
        %{
          "crit" => planned("status: draft\n", %{radius: "critical"}),
          "small" => planned("status: draft\n", %{radius: "contained"}),
          "p" => %{tasks: tasks(["1.1 Edit `lib/p.ex`"]), meta: "status: approved\n"}
        },
        config:
          "[on_wait: \"cat >> #{log}; echo >> #{log}\", models: [coder: \"opus\", fallback: \"sonnet\"]]"
      )

    {{:ok, :waiting, _}, _} =
      run_loop(
        root,
        ["p"],
        for(i <- 1..4, do: %{write: %{"lib/r#{i}.ex" => "RED"}, delete: ["lib/r#{i - 1}.ex"]})
      )

    {root, log}
  end

  defp calls(log) do
    if File.exists?(log),
      do: log |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1),
      else: []
  end

  defp digests(root),
    do: Enum.filter(Lagrange.Loop.Inbox.items(root), &(&1.kind == "digest"))

  test "coding-loop/FR-025/S1 three reads of one base send one digest", %{dir: dir} do
    {root, log} = fixture(dir)

    for _ <- 1..3 do
      decision = tick(root)
      assert decision.start == [] and decision.plan == []
    end

    assert [call] = calls(log)
    assert [%{"change" => "crit", "kind" => "approval"}] = call["person"]
    assert call["orchestrator"] == 2
    assert [_digest] = digests(root)
  end

  test "coding-loop/FR-025/S2 a new base commit sends the digest once more", %{dir: dir} do
    {root, log} = fixture(dir)
    a = tick(root).commit

    write!(root, "README.md", "moved\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Move the base"])
    b = tick(root).commit
    tick(root)

    assert Enum.map(calls(log), & &1["commit"]) == [a, b]
    assert [digest] = digests(root)
    assert digest.key == "digest:" <> b
  end
end
