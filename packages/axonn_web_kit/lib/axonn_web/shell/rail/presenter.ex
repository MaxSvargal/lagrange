defmodule AxonnWeb.Shell.Rail.Presenter do
  @moduledoc """
  Pure mapping behind `AxonnWeb.Shell.Rail` and
  the product's landing arrangement: activity order and the
  words both lists name projects and sessions with. One module, so the rail and
  the landing index cannot call the same session two different things.
  """

  use Gettext, backend: AxonnWeb.Gettext

  alias AxonnWeb.Shell.Draft

  @doc """
  Newest activity first. A project's activity is its newest session's; one
  with no sessions sinks to the end.
  """
  @spec ordered_projects([map()]) :: [map()]
  def ordered_projects(projects), do: Enum.sort_by(projects, &project_activity/1, :desc)

  @doc "One project's sessions, newest activity first."
  @spec ordered_sessions([map()]) :: [map()]
  def ordered_sessions(conversations), do: Enum.sort_by(conversations, &activity/1, :desc)

  @doc """
  The organization's `limit` newest sessions across every project, each with
  its project: a session's name alone does not say where it is.
  """
  @spec recent_sessions([map()], pos_integer()) :: [%{conversation: map(), project: map()}]
  def recent_sessions(projects, limit) do
    projects
    |> Enum.flat_map(fn view ->
      Enum.map(view.conversations, &%{conversation: &1, project: view.project})
    end)
    |> Enum.sort_by(&activity(&1.conversation), :desc)
    |> Enum.take(limit)
  end

  @doc "The open project's name, found in the list drawn beside it so the two agree."
  @spec project_label([map()], term()) :: String.t()
  def project_label(projects, open_project_id) do
    case Enum.find(projects, &(&1.project.id == open_project_id)) do
      %{project: %{name: name}} when is_binary(name) -> name
      _none -> gettext("No project open")
    end
  end

  @doc """
  The new-session field's draft attributes, keyed only by a project the rail
  lists: before the mount reads it, the open id is the address's, and the frame
  must not echo it (`SC-007`).
  """
  def new_session_draft(projects, open_project_id) do
    if Enum.any?(projects, &(&1.project.id == open_project_id)),
      do: Draft.field(Draft.form("conversation-new", open_project_id)),
      else: %{}
  end

  @doc """
  The conversation `conversation` was forked from, as `%{id:, title:}`, or
  `nil` for one that is not a fork. The title is the source's label when
  `conversations` lists it, else "a conversation".
  """
  @spec fork_source(map(), [map()]) :: %{id: String.t(), title: String.t()} | nil
  def fork_source(%{thread: %{forked_from_thread_id: source_id}}, conversations)
      when is_binary(source_id) do
    title =
      case Enum.find(conversations, &(&1.thread.id == source_id)) do
        nil -> gettext("a conversation")
        source -> session_label(source)
      end

    %{id: source_id, title: title}
  end

  def fork_source(_conversation, _conversations), do: nil

  @doc "A session's name; an unnamed one is said so, in both lists."
  @spec session_label(map()) :: String.t()
  def session_label(%{thread: %{title: title}}) when is_binary(title) and title != "", do: title
  def session_label(_conversation), do: untitled()

  @doc "What a name field shows when empty."
  @spec untitled() :: String.t()
  def untitled, do: gettext("Untitled conversation")

  @doc "A session count in words: never \"1 sessions\"."
  @spec session_count_label([map()]) :: String.t()
  def session_count_label([]), do: "No sessions yet"
  def session_count_label([_one]), do: "1 session"
  def session_count_label(conversations), do: "#{length(conversations)} sessions"

  # The newest session's `updated_at`: when a builder last did something there.
  defp project_activity(%{conversations: conversations}),
    do: conversations |> Enum.map(&activity/1) |> Enum.max(fn -> -1 end)

  defp activity(%{thread: %{updated_at: %DateTime{} = at}}),
    do: DateTime.to_unix(at, :microsecond)

  defp activity(_conversation), do: -1
end
