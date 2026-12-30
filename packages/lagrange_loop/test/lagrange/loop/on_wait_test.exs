defmodule Lagrange.Loop.OnWaitTest do
  # protects: coding-loop/FR-010 a change request a coder files runs `on_wait`
  # once with the reason it is the person's, and a broken notifier stops nothing.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Event

  @scr "openspec/changes/c/scr/001-the-spec-is-wrong.md"
  @spec_path "openspec/specs/coding-loop/spec.md"

  defp root!(dir, on_wait, files \\ []) do
    repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}},
      config: "[on_wait: #{inspect(on_wait)}]",
      files: files
    )
  end

  # The coder of 2.1 files `text`, then the one of 2.2 works.
  defp file!(root, text) do
    run_loop(root, ["c"], [%{write: %{@scr => text}}, %{write: %{"lib/b.ex" => "b"}}])
  end

  defp repo_events(root, kind),
    do: Event |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and &1.kind == kind))

  @tag scenario: "coding-loop/FR-010/S1"
  test "a change request reaches the person", %{dir: dir} do
    kept = Path.join(dir, "kept.jsonl")

    root =
      root!(dir, "cat >> #{kept}; echo >> #{kept}", %{
        @spec_path => "### Requirement: `coding-loop/FR-395` - a stop\n"
      })

    {{:ok, :waiting, loop}, _} = file!(root, "`coding-loop/FR-395` leaves out a stopped loop.\n")
    run = Enum.find(runs(loop), &(&1.state == :waiting))

    assert [input] =
             kept |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

    assert %{"kind" => "change_request", "change" => "c", "task" => "2.1", "path" => @scr} = input
    assert input["run"] == run.id
    assert input["ask"] == run.ask
    assert input["reason"] == "names the archived requirement coding-loop/FR-395"
    assert %{state: :converged} = Enum.find(runs(loop), &(&1.task == "2.2"))
  end

  @tag scenario: "coding-loop/FR-010/S2"
  test "a broken notifier does not stop the loop", %{dir: dir} do
    root = root!(dir, "echo no route; exit 3")
    {{:ok, :waiting, loop}, _} = file!(root, "The rule sits in `openspec/principles.md`.\n")

    assert [%{data: %{"status" => 3, "output" => "no route\n", "input" => input}}] =
             repo_events(root, "on_wait_failed")

    assert input["reason"] == "names openspec/principles.md, a file outside its change"
    assert %{state: :converged} = Enum.find(runs(loop), &(&1.task == "2.2"))
  end
end
