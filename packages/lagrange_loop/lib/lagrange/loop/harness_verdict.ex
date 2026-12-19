defmodule Lagrange.Loop.HarnessVerdict do
  @moduledoc """
  A gate verdict the harness caused, never a red of the change (`coding-loop/FR-10177`):
  exit 75, a named environment, or a failed run naming no step and no finding. `heal/2`
  warms a slot whose build links dangle; a finish gate that stays harness after it is
  requeued (`requeued/0`) with the watch's host backoff and one `harness:` item, and
  `sweep/1` requeues the changes a finish gate parked on such a verdict before this rule
  (`coding-loop/FR-10178`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Warm
  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Item}

  @requeued "finish_requeued"
  @parked "^the finish gate failed( after [0-9]+ repair\\(s\\))?: (;|$)"

  @doc "The event kind that requeues a loop's change."
  @spec requeued() :: String.t()
  def requeued, do: @requeued

  @doc "Whether the failed `check` is the harness's."
  @spec harness?(map()) :: boolean()
  def harness?(%{passed: true}), do: false
  def harness?(%{environment: :wall_time}), do: false
  def harness?(%{exit: 75}), do: true
  def harness?(%{environment: env}) when env != nil, do: true
  def harness?(check), do: Map.get(check, :failing, []) == [] and check.findings == []

  @doc """
  Points `worktree`'s dangling build links at its own `deps/` (`Warm.relink/1`), then warms it
  from the checkout `root` when a build link still dangles; the findings it mended.
  """
  @spec heal(Path.t(), Path.t()) :: [Warm.finding()]
  def heal(worktree, root) do
    Warm.relink(worktree)

    case Warm.check(worktree) do
      [] ->
        []

      findings ->
        Warm.warm(worktree, from: root, mix: System.find_executable("mix"))
        findings
    end
  end

  @doc """
  Requeues each change a finish gate parked on a harness verdict: its question closes and
  its loop is marked `requeued/0`, for the watch to start it again.
  """
  @spec sweep(Path.t()) :: :ok
  def sweep(root) do
    items =
      Item
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        is_nil(closed_at) and like(key, "finish:%:finish_gate") and
          fragment("? ~ ?", reason, ^@parked)
      )
      |> Ash.read!()

    if items != [] do
      changes = Enum.map(items, & &1.change)

      loops =
        Event
        |> Ash.Query.for_read(:in_repo, %{repo_root: root})
        |> Ash.Query.filter(kind == "finish_parked" and change in ^changes)
        |> Ash.Query.distinct([:change])
        |> Ash.Query.distinct_sort(inserted_at: :desc)
        |> Ash.read!()

      for %{loop_id: loop, change: change} <- loops, loop != nil do
        Ash.create!(
          Event,
          %{
            loop_id: loop,
            repo_root: root,
            change: change,
            kind: @requeued,
            data: %{"swept" => true}
          },
          action: :record
        )
      end

      Enum.each(items, &Inbox.close_item(&1, "requeued: a harness verdict"))
    end

    :ok
  end
end
