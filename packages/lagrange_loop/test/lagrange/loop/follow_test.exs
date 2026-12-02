defmodule Lagrange.Loop.FollowTest do
  # protects: coding-loop/FR-1986 `follow CHANGE` prints the newest loop's
  # events as they are written and exits by how the loop ends.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the command runs mix lagrange.loop in the repository, which changes the process cwd"

  alias Lagrange.Loop.Follow
  alias Lagrange.Loop.Store.{Event, Loop}

  defp live!(root) do
    Ash.create!(
      Loop,
      %{
        repo_root: root,
        changes: ["c"],
        base: "main",
        kind: "code",
        commit: git!(root, ["rev-parse", "HEAD"])
      },
      action: :start
    )
  end

  defp event!(root, loop, kind, data) do
    Ash.create!(Event, %{loop_id: loop.id, repo_root: root, change: "c", kind: kind, data: data},
      action: :record
    )
  end

  defp follow(root, ending) do
    {:ok, out} = Agent.start_link(fn -> [] end)

    code =
      Follow.follow(root, "c",
        print: fn line -> Agent.update(out, &[line | &1]) end,
        sleep: fn _ms -> ending.() end
      )

    {code, out |> Agent.get(& &1) |> Enum.reverse()}
  end

  @tag scenario: "coding-loop/FR-1986/S1"
  test "a landing prints the landed event and exits 0", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    loop = live!(root)
    event!(root, loop, "task_started", %{"task" => "1.1"})

    {code, lines} =
      follow(root, fn ->
        event!(root, loop, "landed", %{"merge" => "abc", "pushed" => true})
        Ash.update!(loop, %{outcome: :converged}, action: :finish)
      end)

    assert code == 0
    assert Enum.any?(lines, &(&1 =~ "task_started"))
    assert Enum.any?(lines, &(&1 =~ "landed"))
    assert List.last(lines) =~ "ended converged"
  end

  @tag scenario: "coding-loop/FR-1986/S2"
  test "a loop that ends waiting exits 10", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    loop = live!(root)

    {code, _lines} =
      follow(root, fn -> Ash.update!(loop, %{outcome: :waiting}, action: :finish) end)

    assert code == 10
  end

  test "no loop of the change exits 3 through the command", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    LagrangeTestKit.Shell.capture()

    assert catch_exit(File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["follow", "c"]) end)) ==
             {:shutdown, 3}
  end
end
