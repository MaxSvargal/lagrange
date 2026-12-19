defmodule Lagrange.Loop.PriorityHold do
  @moduledoc """
  The hold `unprioritized` (`coding-loop/FR-233`): while it is set, the
  watch starts only changes whose metadata sets a `priority:`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.Hold

  @target "unprioritized"

  @doc "Why changes without a priority are held in `root`, or `nil`."
  @spec reason(Path.t()) :: String.t() | nil
  def reason(root) do
    Enum.find_value(active(root), fn hold ->
      "held by #{hold.by}: only changes with a priority start (#{hold.reason}); " <>
        "set one with mix lagrange.loop priority or lift it with mix lagrange.loop resume --unprioritized"
    end)
  end

  @doc """
  Sets the hold in `root` for `by`, the person or the orchestrator; `extra`
  the event, act and lift of an event hold (`coding-loop/FR-906`).
  """
  @spec pause(Path.t(), String.t(), String.t(), map()) :: :ok
  def pause(root, by, reason, extra \\ %{}) do
    Ash.create!(
      Hold,
      Map.merge(
        %{
          repo_root: root,
          target: @target,
          reason: reason,
          by: by,
          lifts: "resume --unprioritized"
        },
        extra
      ),
      action: :place
    )

    :ok
  end

  @doc "Lifts the hold in `root` for `by`; `{:ok, holds lifted}`."
  @spec resume(Path.t(), String.t()) :: {:ok, non_neg_integer()}
  def resume(root, by) do
    holds = active(root)
    Enum.each(holds, &Ash.update!(&1, %{lifted_by: by}, action: :lift))
    {:ok, length(holds)}
  end

  @doc "The active holds of `root` and of every repository, oldest first, one line each."
  @spec lines(Path.t()) :: [String.t()]
  def lines(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(is_nil(repo_root) or repo_root == ^root)
    |> Ash.read!()
    |> Enum.map(fn hold ->
      lift =
        cond do
          String.starts_with?(hold.lifts, "itself") -> "lifts "
          hold.by == "file" -> "lifts on a "
          hold.event != nil -> "lifts on "
          Lagrange.Loop.HoldLift.condition?(hold.lifts) -> "lifts on "
          # `coding-loop/FR-1896`: an orchestrator's lift condition in words.
          not String.starts_with?(hold.lifts, "resume") -> "lifts when "
          true -> "lift with mix lagrange.loop "
        end

      "  #{hold.target}: set by #{hold.by}: #{hold.reason}; #{lift}#{hold.lifts}#{event(hold)}; placed #{Lagrange.Loop.HoldLift.age(hold.inserted_at)} ago" <>
        source(hold)
    end)
  end

  # coding-loop/FR-906: an event hold names the value last read and its act.
  defp event(%{event: nil}), do: ""

  defp event(hold),
    do: " (#{hold.event_value || "unmet"})" <> if(hold.act, do: ", then #{hold.act}", else: "")

  # coding-loop/FR-428: a `change:` hold names its source, the file or the database.
  defp source(%{target: "change:" <> _, by: by}) when by != "file", do: "; source database"
  defp source(_hold), do: ""

  defp active(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == @target and (is_nil(repo_root) or repo_root == ^root))
    |> Ash.read!()
  end
end
