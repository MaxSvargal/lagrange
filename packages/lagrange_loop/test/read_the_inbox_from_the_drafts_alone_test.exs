# protects: coding-loop/FR-12418 the inbox reads the planned drafts alone and leaves the watch's checkout, the roadmap and the withdrawals to the watch
defmodule Lagrange.Loop.ReadTheInboxFromTheDraftsAloneTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "the inbox runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Decide, Inbox, Watch}
  alias Lagrange.Loop.Store.TaskRun

  defp inbox!(root) do
    root
    |> File.cd!(fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(["inbox"], []) end) end)
    |> String.split("\n", trim: true)
  end

  defp parked!(root, task) do
    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: parked_loop!(root, "c").id,
          repo_root: root,
          change: "c",
          task: task,
          branch: "loop/c/x"
        },
        action: :start
      )

    Ash.update!(run, %{ask: "blocked: task #{task}: needs a person"}, action: :park)
  end

  test "the planned drafts are those of the whole reading, and only the open changes are read",
       %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "a" => planned("status: draft\n"),
          "b" => planned("status: draft\nblast_radius: critical\n"),
          "c" => planned("status: approved\n"),
          "d" => planned("status: draft\ndeferred: v2\n"),
          "e" => %{tasks: tasks(["1.1 Build it"]), meta: "status: draft\n"}
        },
        files: %{
          "openspec/changes/archive/2026-01-01-old/specs/x/spec.md" => "## ADDED Requirements\n",
          "openspec/specs/x/spec.md" => "# x\n"
        }
      )

    settings = Gatehouse.OpenSpec.settings(root)
    whole = for r <- Watch.read(root, settings), r.state == :awaiting_approval, do: r

    test = self()

    Gatehouse.Config.put_scoped(:file_reader, fn path ->
      send(test, {:read, path})
      :file.read_file(path, [:raw])
    end)

    drafts = Watch.drafts(root, settings)
    assert Enum.map(drafts, & &1.id) == ["a", "b"]
    assert drafts == for(r <- whole, do: Map.take(r, [:id, :state, :person]))
    {:messages, messages} = Process.info(self(), :messages)
    read = for {:read, path} <- messages, do: Path.relative_to(path, root)
    assert "openspec/changes/a/.openspec.yaml" in read

    refute Enum.any?(
             read,
             &String.starts_with?(&1, ["openspec/specs", "openspec/changes/archive"])
           )
  end

  test "the command moves no checkout and leaves a stale ask to the watch", %{dir: dir} do
    root =
      repo!(dir, %{
        "a" => planned("status: draft\n"),
        "c" => %{tasks: tasks(["1.1 (attended, {person: machine}) Sign in"])}
      })

    run = parked!(root, "1.1")
    lines = inbox!(root)

    assert Enum.any?(lines, &(&1 =~ ~r/^a\t\w+\tapproval\ta\t/))
    assert Enum.any?(lines, &String.starts_with?(&1, String.slice(run.id, 0, 8)))
    assert Ash.get!(TaskRun, run.id).state == :waiting
    assert [_main] = root |> git!(["worktree", "list"]) |> String.split("\n", trim: true)
  end

  test "the addressees of many asks come from one query", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})
    [one, two] = for task <- ["1.1", "1.2"], do: parked!(root, task)
    {:ok, _} = Decide.escalate(root, {:run, two.id})

    test = self()
    handler = "addressees-#{System.unique_integer()}"

    :telemetry.attach(
      handler,
      [:lagrange, :loop, :repo, :query],
      fn _, _, _, _ -> if self() == test, do: send(test, :query) end,
      nil
    )

    found = Decide.addressees(root, [one, two])
    :telemetry.detach(handler)

    assert found[one.id] == "orchestrator"
    assert found[two.id] == "person"
    assert_received :query
    refute_received :query
    assert for(e <- Inbox.entries(root, []), do: e.addressee) == ["orchestrator", "person"]
  end
end
