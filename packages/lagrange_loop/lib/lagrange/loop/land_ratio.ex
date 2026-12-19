defmodule Lagrange.Loop.LandRatio do
  @moduledoc """
  The converged-to-landed ratio of a repository (`coding-loop/FR-10241`): over
  the last six hours, the `landed` and `task_landed` events per `closed` task
  run, shown by `mix lagrange.loop status`; under 0.8 one `land_ratio` item
  for the orchestrator, keyed by the repository.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Event

  @window_s 6 * 3600
  @floor 0.8

  @doc "The converged task runs, the landings and their ratio (nil with no run) of `root` before `now`."
  @spec figures(Path.t(), DateTime.t()) :: %{
          converged: non_neg_integer(),
          landed: non_neg_integer(),
          ratio: float() | nil
        }
  def figures(root, now) do
    since = DateTime.add(now, -@window_s)
    converged = count(root, ["closed"], since)
    landed = count(root, ["landed", "task_landed"], since)

    %{
      converged: converged,
      landed: landed,
      ratio: if(converged > 0, do: Float.round(landed / converged, 2))
    }
  end

  defp count(root, kinds, since) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind in ^kinds and inserted_at >= ^since)
    |> Ash.count!()
  end

  @doc "The `landing:` line of `figures/2`."
  @spec line(map()) :: String.t()
  def line(%{converged: c, landed: l, ratio: r}),
    do: "landing: #{l} landed of #{c} converged in 6 h, ratio #{r || "n/a"} (floor #{@floor})"

  @doc "Opens or refreshes the `land_ratio` item of `root` while the ratio is under 0.8, closes it otherwise."
  @spec check(Path.t(), keyword(), DateTime.t()) :: :low | :ok
  def check(root, config, now) do
    key = "land_ratio:" <> Path.basename(root)
    f = figures(root, now)

    if f.ratio != nil and f.ratio < @floor do
      reason = line(f) <> "; converged work is not reaching the base"
      data = %{"converged" => f.converged, "landed" => f.landed, "ratio" => f.ratio}

      attrs = %{
        kind: "land_ratio",
        addressee: "orchestrator",
        key: key,
        reason: reason,
        evidence: "mix lagrange.loop status",
        data: data
      }

      if Inbox.alert(root, config, attrs) == :open, do: Inbox.revise(root, key, reason, data)
      :low
    else
      Inbox.close(root, key)
      :ok
    end
  end
end
