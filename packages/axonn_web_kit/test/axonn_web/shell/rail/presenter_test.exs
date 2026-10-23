defmodule AxonnWeb.Shell.Rail.PresenterTest do
  use ExUnit.Case, async: true
  # guards: unstated -- the rail lists projects and sessions newest first

  alias AxonnWeb.Shell.Rail.Presenter

  defp session(id, at, title \\ "s"),
    do: %{thread: %{id: id, title: title, updated_at: at}}

  defp project(id, conversations, name \\ "p"),
    do: %{project: %{id: id, name: name}, conversations: conversations}

  @old ~U[2026-09-01 10:00:00Z]
  @new ~U[2026-09-02 10:00:00Z]

  @tag subject: "AxonnWeb.Shell.Rail.Presenter/sessions-newest-first-undated-last"
  test "sessions are newest first, undated last" do
    sessions = [session("undated", nil), session("old", @old), session("new", @new)]

    assert Enum.map(Presenter.ordered_sessions(sessions), & &1.thread.id) ==
             ["new", "old", "undated"]
  end

  @tag subject: "AxonnWeb.Shell.Rail.Presenter/projects-activity-newest-sessions-empty"
  test "a project's activity is its newest session's; an empty one sinks" do
    projects = [
      project("empty", []),
      project("stale", [session("s1", @old)]),
      project("fresh", [session("s2", @old), session("s3", @new)])
    ]

    assert Enum.map(Presenter.ordered_projects(projects), & &1.project.id) ==
             ["fresh", "stale", "empty"]
  end

  @tag subject: "AxonnWeb.Shell.Rail.Presenter/recent-sessions-cross-projects-newest"
  test "recent sessions cross projects, newest first, capped, each with its project" do
    projects = [project("a", [session("a1", @old)]), project("b", [session("b1", @new)])]

    assert [%{conversation: %{thread: %{id: "b1"}}, project: %{id: "b"}}] =
             Presenter.recent_sessions(projects, 1)

    assert length(Presenter.recent_sessions(projects, 6)) == 2
  end

  @tag subject: "AxonnWeb.Shell.Rail.Presenter/heading-names-open-project-says"
  test "the heading names the open project, or says none is" do
    projects = [project("a", [], "Alpha")]

    assert Presenter.project_label(projects, "a") == "Alpha"
    assert Presenter.project_label(projects, "zzz") == "No project open"
    assert Presenter.project_label(projects, nil) == "No project open"
  end

  @tag subject: "AxonnWeb.Shell.Rail.Presenter/unnamed-session-untitled-both-lists"
  test "an unnamed session is untitled in both lists" do
    assert Presenter.session_label(session("a", @old, "Named")) == "Named"

    for title <- [nil, ""] do
      assert Presenter.session_label(session("a", @old, title)) == Presenter.untitled()
    end
  end

  @tag subject: "AxonnWeb.Shell.Rail.Presenter/counts-said-words"
  test "counts are said in words" do
    assert Presenter.session_count_label([]) == "No sessions yet"
    assert Presenter.session_count_label([:one]) == "1 session"
    assert Presenter.session_count_label([:one, :two]) == "2 sessions"
  end
end
