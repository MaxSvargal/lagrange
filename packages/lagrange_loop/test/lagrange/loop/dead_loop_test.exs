defmodule Lagrange.Loop.DeadLoopTest do
  # protects: coding-loop/FR-1985 a loop with no outcome whose process is
  # gone ends orphaned at `resume --change`, which then hands it back.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the command runs mix lagrange.loop in the repository, which changes the process cwd"

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Loop}

  @changes %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First"])})}

  @tag scenario: "coding-loop/FR-1985/S1"
  test "resume after a silent exit ends the loop orphaned and hands it back", %{dir: dir} do
    root = repo!(dir, @changes)
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])

    loop =
      Loop
      |> Ash.create!(
        %{
          repo_root: root,
          changes: ["c"],
          base: "main",
          kind: "code",
          commit: git!(root, ["rev-parse", "HEAD"])
        },
        action: :start
      )
      |> Ash.update!(%{owner: String.trim(pid)}, action: :place)

    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["resume", "--change", "c"]) end)
    assert_received {:mix_shell, :info, ["lifted " <> _]}
    assert_received {:mix_shell, :info, [said]}

    refute said =~ "is live"
    assert said =~ "handed loop #{String.slice(loop.id, 0, 8)} of change c back to the watch"
    assert Ash.get!(Loop, loop.id).outcome == :failed

    assert [orphaned] =
             Event |> Ash.Query.filter(loop_id == ^loop.id and kind == "orphaned") |> Ash.read!()

    assert orphaned.data["owner"] == String.trim(pid)
    assert orphaned.data["last_seen"]
    assert orphaned.data["reason"] =~ "its owner is gone"
  end
end
