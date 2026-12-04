defmodule Lagrange.Loop.ViewsTest do
  # protects: coding-loop/FR-230 the decision log and the merge queue files
  # are views of the store, and a hand edit is reported, never read back.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator

  defp fixture(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    root = File.cd!(root, fn -> File.cwd!() end)

    for n <- 1..3 do
      data = %{"what" => "w#{n}", "why" => "y#{n}", "evidence" => ["a#{n}.ex"], "undo" => "none"}
      data = if n == 3, do: Map.put(data, "reverses", "d1"), else: data

      {:ok, _} =
        Orchestrator.put(root, "decision", "d#{n}", "decision #{n}",
          person: "ann",
          data: data,
          env: %{"CLAUDECODE" => "1"}
        )
    end

    {:ok, _} = Orchestrator.put(root, "merge", "m1", "lane/a", person: "ann")
    {:ok, _} = Orchestrator.put(root, "merge", "m2", "lane/b", person: "ann")
    root
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp render!(root, views) do
    for name <- ["decisions", "queue"] do
      path = Path.join(views, name)
      loop!(root, ["view", name, "--out", path])
      File.read!(path)
    end
  end

  @tag scenario: "coding-loop/FR-230/S1"
  test "a render is stable", %{dir: dir} do
    root = fixture(dir)
    views = Path.join(dir, "views")

    [decisions, queue] = render!(root, views)
    assert render!(root, views) == [decisions, queue]

    for {text, name} <- [{decisions, "decisions"}, {queue, "queue"}] do
      assert [header | _] = String.split(text, "\n")
      assert header =~ "mix lagrange.loop view #{name}"
      assert header =~ ~r/body [0-9a-f]{12}/
    end

    [_header | rows] = String.split(decisions, "\n", trim: true)
    assert length(rows) == 4
    assert Enum.all?(rows, &(length(String.split(&1, "\t")) == 9))
    assert hd(rows) == "date\tperson\trepo\tactor\twhat\twhy\tevidence\tundo\treversed-by"
    assert Enum.at(rows, 1) =~ ~r/\tann\tproduct\torchestrator\tw1\ty1\ta1\.ex\tnone\td3$/
    assert queue =~ "- m1 (queued): lane/a"
  end

  @tag scenario: "coding-loop/FR-230/S2"
  test "a hand edit is detected, not absorbed", %{dir: dir} do
    root = fixture(dir)
    views = Path.join(dir, "views")
    File.mkdir_p!(views)
    loop!(root, ["view", "decisions", "--out", Path.join(views, "decisions.tsv")])
    loop!(root, ["view", "queue", "--out", Path.join(views, "merge-queue.md")])
    original = File.read!(Path.join(views, "decisions.tsv"))
    ledger = Orchestrator.list(root)

    edited = String.replace(original, "\tw2\t", "\tw2 by hand\t")
    File.write!(Path.join(views, "decisions.tsv"), edited)

    out = loop!(root, ["view", "--check", "--dir", views])
    assert out =~ ~r/drifted .*decisions\.tsv: line 4 reads .*w2 by hand/
    assert out =~ "ok " <> Path.join(views, "merge-queue.md")
    assert File.read!(Path.join(views, "decisions.tsv")) == edited
    assert Orchestrator.list(root) == ledger

    loop!(root, ["view", "decisions", "--out", Path.join(views, "decisions.tsv")])
    assert File.read!(Path.join(views, "decisions.tsv")) == original
    assert Orchestrator.list(root) == ledger
  end

  @tag scenario: "coding-loop/FR-230/S3"
  test "no reader takes a view as input" do
    files =
      Path.wildcard(Path.expand("../../../lib/**/*.ex", __DIR__)) --
        [Path.expand("../../../lib/lagrange/loop/views.ex", __DIR__)]

    skill = Path.wildcard(Path.join(Lagrange.Loop.State.skill(), "**/*.md"))

    read =
      ~r/File\.(read|read!|stream!|open|open!)\([^\n]*(Views\.(path|dir)|decisions\.tsv|merge-queue\.md)/

    assert files != [] and skill != []

    for file <- files, text = File.read!(file) do
      refute text =~ read, "#{file} reads a view file"

      refute text =~ ~r/\.claude\/orchestrator|"\.claude", "orchestrator"/,
             "#{file} names the view directory"
    end

    for file <- skill, text = File.read!(file) do
      refute text =~ ~r/decisions\.tsv|merge-queue\.md/, "#{file} reads a view file"
    end
  end
end
