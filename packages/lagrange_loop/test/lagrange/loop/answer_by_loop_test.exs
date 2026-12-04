# protects: coding-loop/FR-1628 answer and decide take a loop id or a change name for its one waiting run
defmodule Lagrange.Loop.AnswerByLoopTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "the answer runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Decide
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  defp loop!(root, change, id) do
    Loop
    |> Ash.Changeset.for_create(:start, %{
      repo_root: root,
      changes: [change],
      base: "main",
      kind: "code"
    })
    |> Ash.Changeset.force_change_attribute(:id, id)
    |> Ash.create!()
  end

  defp parked!(root, loop, change, task, id \\ nil) do
    changeset =
      Ash.Changeset.for_create(TaskRun, :start, %{
        loop_id: loop.id,
        repo_root: root,
        change: change,
        task: task,
        branch: "loop/#{change}/#{String.slice(loop.id, 0, 8)}"
      })

    changeset =
      if id, do: Ash.Changeset.force_change_attribute(changeset, :id, id), else: changeset

    run = Ash.create!(changeset)
    Ash.update!(run, %{ask: "change #{change} task #{task}: which way?"}, action: :park)
  end

  defp decision(run) do
    Item
    |> Ash.read!()
    |> Enum.find(&(&1.target == "ask:" <> run.id))
    |> then(&(&1 && &1.decision))
  end

  defp cli(root, args) do
    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end)
    end)
  end

  defp short(run), do: String.slice(run.id, 0, 8)

  describe "coding-loop/FR-1628" do
    @tag scenario: "coding-loop/FR-1628/S1"
    test "a loop id with one waiting run is answered", %{dir: dir} do
      root = repo!(dir, %{})
      loop = loop!(root, "c1", "f893bc41-0000-4000-8000-000000000001")
      run = parked!(root, loop, "c1", "1.1")

      other_loop = loop!(root, "c2", "0b0b0b0b-0000-4000-8000-000000000002")
      decoy = parked!(root, other_loop, "c2", "1.1", "f893bc41-1111-4000-8000-000000000003")

      shadow =
        parked!(root, loop!(root, "c3", "f893bc41-1111-4000-8000-000000000004"), "c3", "1.1")

      out = cli(root, ["answer", "f893bc41-0", "merge main and continue", "--by", "orchestrator"])

      assert out =~ "run #{short(run)}: answer recorded"
      assert decision(run) == "merge main and continue"
      assert decision(decoy) == nil
      assert decision(shadow) == nil

      assert {:ok, :decided, _} = Decide.decide(root, {:run, "f893bc41-1111-4000"}, "a run id")
      assert decision(decoy) == "a run id"
      assert decision(shadow) == nil
    end

    @tag scenario: "coding-loop/FR-1628/S2"
    test "several waiting runs are listed, not guessed", %{dir: dir} do
      root = repo!(dir, %{})
      loop = loop!(root, "c1", "5e5e5e5e-0000-4000-8000-000000000001")
      r1 = parked!(root, loop, "c1", "1.1")
      r2 = parked!(root, loop, "c1", "2.1")

      error =
        assert_raise Mix.Error, fn -> cli(root, ["answer", "c1", "x", "--by", "orchestrator"]) end

      assert error.message =~ short(r1)
      assert error.message =~ short(r2)
      assert decision(r1) == nil
      assert decision(r2) == nil
      assert Ash.get!(TaskRun, r1.id).state == :waiting
      assert Ash.get!(TaskRun, r2.id).state == :waiting

      assert {:error, reason} = Decide.decide(root, {:run, "5e5e5e5e"}, "x")
      assert reason =~ short(r1) and reason =~ short(r2)
    end

    test "nothing waiting is named", %{dir: dir} do
      root = repo!(dir, %{})

      assert {:error, reason} = Decide.decide(root, {:run, "nochange"}, "x")
      assert reason =~ "no run nochange"
      assert reason =~ "no loop or change nochange has a waiting run"
    end
  end
end
