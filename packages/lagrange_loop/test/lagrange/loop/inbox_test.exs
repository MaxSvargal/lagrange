defmodule Lagrange.Loop.InboxTest do
  # protects: coding-loop/FR-037 the inbox and `on_wait` give one reason and one
  # file, and an answered ask leaves; coding-loop/FR-054 an ask goes to the
  # orchestrator, a change request or an escalated ask to the person.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.TaskRun

  @scr "openspec/changes/c/scr/001-the-spec-is-wrong.md"

  defp root!(dir, changes) do
    kept = Path.join(dir, "kept.jsonl")
    {repo!(dir, changes, config: "[on_wait: \"cat >> #{kept}; echo >> #{kept}\"]"), kept}
  end

  defp sent(kept) do
    case File.read(kept) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      {:error, :enoent} -> []
    end
  end

  defp loop!(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)

  defp waiting!(root) do
    loop = parked_loop!(root, "c")

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c"},
      action: :start
    )
    |> Ash.update!(%{ask: "which lot?"}, action: :park)
  end

  defp short(run), do: String.slice(run.id, 0, 8)

  @tag scenario: "coding-loop/FR-037/S1"
  test "an escalated change request", %{dir: dir} do
    {root, kept} = root!(dir, %{"c" => planned("status: approved\n", %{radius: "critical"})})
    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{write: %{@scr => "evidence\n"}}])
    [run] = Enum.filter(runs(loop), &(&1.state == :waiting))

    status = loop!(root, ["status"])
    assert [_, section] = String.split(status, "For the person:\n")
    assert [line | _] = String.split(section, "\n")
    assert line =~ "  run #{short(run)} c 1.1: change request filed: #{@scr}"
    assert line =~ "(for the person: critical)"

    assert [line] = root |> loop!(["inbox", "--for", "person"]) |> String.split("\n", trim: true)
    assert [id, "person", "change_request", "c 1.1", reason, _evidence] = String.split(line, "\t")
    assert id == short(run)
    assert reason =~ @scr
    assert reason =~ "(for the person: critical)"

    refute loop!(root, ["inbox", "--for", "orchestrator"]) =~ short(run)
    assert [%{"reason" => "critical", "path" => @scr}] = sent(kept)
  end

  @tag scenario: "coding-loop/FR-037/S2"
  test "an answered item leaves the inbox", %{dir: dir} do
    {root, _kept} = root!(dir, %{"c" => planned()})
    run = waiting!(root)
    assert loop!(root, ["inbox"]) =~ "which lot?"
    assert loop!(root, ["status"]) =~ "waiting - which lot?"

    assert {:ok, :decided, _} =
             Lagrange.Loop.Decide.decide(root, {:run, run.id}, "the first",
               person: "ann",
               effect: fn {:run, run, _item}, _ ->
                 {:ok, Ash.update!(run, %{}, action: :resume)}
               end
             )

    assert loop!(root, ["inbox"]) =~ "nothing waits on a decision"
    refute loop!(root, ["status"]) =~ "waiting - which lot?"
  end

  @tag scenario: ["coding-loop/FR-054/S1", "coding-loop/FR-054/S5"]
  test "a spent bound waits for the orchestrator and holds only its change", %{dir: dir} do
    red = fn n -> %{write: %{"lib/r#{n}.ex" => "RED"}, delete: ["lib/r#{n - 1}.ex"]} end
    green = %{write: %{"lib/b.ex" => "b"}, delete: ["lib/r4.ex"]}
    {root, kept} = root!(dir, %{"c" => planned(), "d" => planned()})

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c", "d"], Enum.map(1..4, red) ++ [green])

    assert %{state: :waiting} = run = Enum.find(runs(loop), &(&1.change == "c"))
    assert %{state: :converged} = Enum.find(runs(loop), &(&1.change == "d"))

    assert loop!(root, ["inbox", "--for", "orchestrator"]) =~
             ~r/^#{short(run)}\t.*after 2 repairs/m

    refute loop!(root, ["inbox", "--for", "person"]) =~ short(run)
    refute loop!(root, ["status"]) =~ "For the person:"
    assert sent(kept) == []
  end

  @tag scenario: "coding-loop/FR-054/S2"
  test "a change request past its change goes to the person", %{dir: dir} do
    {root, kept} = root!(dir, %{"c" => planned()})
    text = "The bound in `openspec/principles.md` is wrong.\n"
    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{write: %{@scr => text}}])
    [run] = Enum.filter(runs(loop), &(&1.state == :waiting))
    reason = "names openspec/principles.md, a file outside its change"

    assert [%{"run" => id, "reason" => ^reason}] = sent(kept)
    assert id == run.id
    assert loop!(root, ["inbox", "--for", "person"]) =~ "(for the person: #{reason})"
    refute loop!(root, ["inbox", "--for", "orchestrator"]) =~ short(run)
  end

  @tag scenario: "coding-loop/FR-054/S4"
  test "the orchestrator escalates with its reason", %{dir: dir} do
    {root, kept} = root!(dir, %{"c" => planned()})
    run = waiting!(root)
    assert loop!(root, ["inbox", "--for", "orchestrator"]) =~ "which lot?"
    assert sent(kept) == []

    loop!(root, [
      "escalate",
      short(run),
      "--by",
      "orchestrator",
      "--reason",
      "the spec is ambiguous"
    ])

    assert [%{"run" => id, "ask" => "which lot?", "reason" => "the spec is ambiguous"}] =
             sent(kept)

    assert id == run.id
    assert loop!(root, ["inbox", "--for", "person"]) =~ "(for the person: the spec is ambiguous)"
  end
end
