defmodule Lagrange.Loop.HarnessVerdict do
  @moduledoc """
  A gate verdict the harness caused, never a red of the change (`coding-loop/FR-10177`):
  exit 75, a named environment, or a failed run naming no step and no finding. `heal/2`
  warms a slot whose build links dangle; a finish gate that stays harness after it is
  requeued (`requeued/0`) with the watch's host backoff and one `harness:` item, and
  `sweep/1` requeues the changes a finish gate parked on such a verdict before this rule
  (`coding-loop/FR-10178`), and once per change a finish parked on a reviewer's `unknown` or
  on a landing push refused for a missing recorded pass (`coding-loop/FR-10308`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.Warm
  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Event, Item}

  @requeued "finish_requeued"
  @parked "^the finish gate failed(?: after \\d+ repair\\(s\\))?: (?:;|$)"
  @review ":review:unknown"
  @no_pass "has no recorded pass"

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
  Requeues each change a finish gate parked on a harness verdict, and each change parked on
  a reviewer's `unknown` not requeued so before: its question closes and its loop is marked
  `requeued/0`, for the watch to start it again after its backoff.
  """
  @spec sweep(Path.t()) :: :ok
  def sweep(root) do
    items =
      Item
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        is_nil(closed_at) and
          ((like(key, "finish:%:finish_gate") and fragment("? ~ ?", reason, ^@parked)) or
             like(key, "finish:%" <> @review) or
             (like(key, "finish:%:land:%") and contains(reason, @no_pass)))
      )
      |> Ash.read!()
      |> once(root)

    if items != [] do
      changes = Enum.map(items, & &1.change)
      marks = for i <- items, m = mark(i), into: %{}, do: {i.change, m}

      loops =
        Event
        |> Ash.Query.for_read(:in_repo, %{repo_root: root})
        |> Ash.Query.filter(
          kind == "finish_parked" and change in ^changes and not is_nil(loop_id)
        )
        |> Ash.Query.distinct(:change)
        |> Ash.Query.distinct_sort(inserted_at: :desc)
        |> Ash.read!()

      rows = for %{loop_id: l, change: c} <- loops, do: requeued(root, l, c, marks)
      Ash.bulk_create!(rows, Event, :record, return_errors?: true, stop_on_error?: true)

      Enum.each(items, &Inbox.close_item(&1, "requeued: a harness verdict"))
    end

    :ok
  end

  defp mark(item) do
    cond do
      String.ends_with?(item.key, @review) -> {"review", "unknown"}
      String.contains?(item.key, ":land:") -> {"landing", "no_pass"}
      true -> nil
    end
  end

  defp requeued(root, loop, change, marks) do
    data = Map.new(List.wrap(marks[change]))

    %{
      loop_id: loop,
      repo_root: root,
      change: change,
      kind: @requeued,
      data: Map.put(data, "swept", true)
    }
  end

  defp once(items, root) do
    changes = for i <- items, mark(i), do: i.change

    retried =
      if changes == [],
        do: MapSet.new(),
        else:
          Event
          |> Ash.Query.for_read(:in_repo, %{repo_root: root})
          |> Ash.Query.filter(
            kind == ^@requeued and change in ^changes and
              (data[:review] == "unknown" or data[:landing] == "no_pass")
          )
          |> Ash.Query.select([:change, :data])
          |> Ash.read!()
          |> MapSet.new(
            &{&1.change, Enum.find(&1.data, fn {k, _} -> k in ["review", "landing"] end)}
          )

    Enum.reject(items, &({&1.change, mark(&1)} in retried))
  end
end
