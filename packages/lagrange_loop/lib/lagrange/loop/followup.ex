defmodule Lagrange.Loop.Followup do
  @moduledoc """
  The follow-up drafts the runner wrote (`coding-loop/FR-041`), as the
  run table records them: which changes on the base are follow-ups, for
  the watch's backlog limit and the inbox.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Event

  @doc "The changes among `rows` that the run table records as follow-ups of `root`."
  @spec open(Path.t(), [map()]) :: MapSet.t()
  def open(root, rows) do
    recorded = recorded(root)
    rows |> Enum.map(& &1.id) |> Enum.filter(&Map.has_key?(recorded, &1)) |> MapSet.new()
  end

  @doc "Each follow-up the run table records in `root`: draft change => its record."
  @spec recorded(Path.t()) :: %{String.t() => map()}
  def recorded(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "followup")
    |> Ash.read!()
    |> Map.new(&{&1.data["draft"], &1.data})
  end
end
