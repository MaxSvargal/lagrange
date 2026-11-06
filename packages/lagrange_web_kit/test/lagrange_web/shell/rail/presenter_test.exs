defmodule LagrangeWeb.Shell.Rail.PresenterTest do
  use ExUnit.Case, async: true
  # guards: unstated -- the rail lists projects and sessions newest first

  alias LagrangeWeb.Shell.Rail.Presenter

  defp session(id, at, title \\ "s"),
    do: %{thread: %{id: id, title: title, updated_at: at}}

  defp project(id, conversations, name \\ "p"),
    do: %{project: %{id: id, name: name}, conversations: conversations}

  @old ~U[2026-09-01 10:00:00Z]
  @new ~U[2026-09-02 10:00:00Z]

  @tag subject: "LagrangeWeb.Shell.Rail.Presenter/sessions-newest-first-undated-last"
  test "sessions are newest first, undated last" do
    sessions = [session("undated", nil), session("old", @old), session("new", @new)]

    assert Enum.map(Presenter.ordered_sessions(sessions), & &1.thread.id) ==
             ["new", "old", "undated"]
  end

  @tag subject: "LagrangeWeb.Shell.Rail.Presenter/projects-activity-newest-sessions-empty"
  test "a project's activity is its newest session's; an empty one sinks" do
    projects = [
      project("empty", []),
      project("stale", [session("s1", @old)]),
      project("fresh", [session("s2", @old), session("s3", @new)])
    ]

    assert Enum.map(Presenter.ordered_projects(projects), & &1.project.id) ==
             ["fresh", "stale", "empty"]
  end

  @tag subject: "LagrangeWeb.Shell.Rail.Presenter/heading-names-open-project-says"
  test "the heading names the open project, or says none is" do
    projects = [project("a", [], "Alpha")]

    assert Presenter.project_label(projects, "a") == "Alpha"
    assert Presenter.project_label(projects, "zzz") == "No project open"
    assert Presenter.project_label(projects, nil) == "No project open"
  end

  @tag subject: "LagrangeWeb.Shell.Rail.Presenter/unnamed-session-untitled-both-lists"
  test "an unnamed session is untitled in both lists" do
    assert Presenter.session_label(session("a", @old, "Named")) == "Named"

    for title <- [nil, ""] do
      assert Presenter.session_label(session("a", @old, title)) == Presenter.untitled()
    end
  end

  @tag subject: "LagrangeWeb.Shell.Rail.Presenter/tasks-open-and-live-history-rest"
  test "tasks hold the open session and every live run; history keeps the rest" do
    live = fn id, at, status -> Map.put(session(id, at), :status, status) end

    projects = [
      project(
        "a",
        [session("open", @old), live.("done", @new, :completed), session("idle", @new)],
        "Alpha"
      ),
      project("b", [
        live.("working", @old, :in_progress),
        live.("asking", @new, :awaiting_decision)
      ]),
      project("c", [live.("queued", nil, :queued)])
    ]

    {tasks, history} = Presenter.split_tasks(projects, "open")

    assert Enum.map(tasks, & &1.conversation.thread.id) == ["asking", "open", "working", "queued"]
    assert hd(tl(tasks)).project.name == "Alpha"

    assert Enum.map(history, &{&1.project.id, Enum.map(&1.history, fn c -> c.thread.id end)}) ==
             [{"a", ["done", "idle"]}, {"b", []}, {"c", []}]

    assert Enum.map(history, &length(&1.conversations)) == [3, 2, 1]
  end

  @tag subject: "LagrangeWeb.Shell.Rail.Presenter/no-runs-no-selection-no-tasks"
  test "with nothing open and no runs, every session stays in history" do
    projects = [project("a", [Map.put(session("s", @old), :status, nil)])]

    assert {[], [%{history: [%{thread: %{id: "s"}}]}]} = Presenter.split_tasks(projects, nil)
  end
end
