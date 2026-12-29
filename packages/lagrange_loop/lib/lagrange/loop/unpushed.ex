defmodule Lagrange.Loop.Unpushed do
  @moduledoc """
  The landings of a repository its mirror does not hold: whether the local
  base is ahead of the mirror by them alone (`coding-loop/FR-1546`), and the
  one inbox item that names them (`coding-loop/FR-1507`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Inbox, Land}
  alias Lagrange.Loop.Store.Event

  @kinds ~w(landed task_landed plan_landed)

  @doc """
  The environment of a landing's gate in `root`: a base ahead of the mirror
  is accepted when each commit it gained is a merge the loop recorded as
  landed and unpushed; any other commit ahead leaves the refusal standing.
  """
  @spec env(Path.t(), String.t()) :: [{String.t(), String.t()}]
  def env(root, base) do
    ahead = "refs/remotes/origin/#{base}..refs/heads/#{base}"

    with {:ok, out} <- Git.run(root, ["rev-list", "--first-parent", ahead]),
         [_ | _] = commits <- String.split(out),
         [] <- commits -- recorded(root, commits) do
      [{"GATEHOUSE_MIRROR_AHEAD_OK", "1"}]
    else
      _ -> []
    end
  end

  @doc """
  Holds the item `unpushed:BASE` of `root` to its landings: open while the last
  day has unpushed ones after the last pushed one, with their count and the
  setting that left them local; closed once the mirror holds the newest.
  """
  @spec sync(Path.t(), keyword(), String.t(), DateTime.t()) :: :ok
  def sync(root, config, base, now \\ DateTime.utc_now()) do
    pushed = root |> landings("true") |> Ash.max!(:seq) || 0
    local = root |> landings("false") |> Ash.Query.filter(seq > ^pushed)
    newest = local |> Ash.Query.sort(seq: :desc) |> Ash.Query.limit(1) |> Ash.read_one!()

    if newest && not held?(root, base, newest.data["merge"]),
      do: raise_item(root, config, base, newest, last_day(local, now)),
      else: Inbox.close(root, "unpushed:" <> base)
  end

  defp last_day(local, now) do
    since = DateTime.add(now, -1, :day)
    local |> Ash.Query.filter(inserted_at > ^since) |> Ash.count!()
  end

  defp held?(root, base, merge) do
    mirror = "refs/remotes/origin/" <> base
    match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", merge, mirror]))
  end

  defp raise_item(_root, _config, _base, _newest, 0), do: :ok

  defp raise_item(root, config, base, %{change: change, data: data} = newest, count) do
    key = "unpushed:" <> base

    reason =
      "#{change} landed on the local #{base} at #{data["merge"]}, and the push did not happen: " <>
        "push #{base} to #{remote(root)}; unpushed landings of the last day: #{count}; " <>
        why(root, config[:push])

    Inbox.open(root, %{
      kind: "unpushed",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "the #{newest.kind} event of #{change}",
      key: key
    })

    Inbox.revise(root, key, reason)
  end

  defp remote(root) do
    case Git.run(root, ["remote", "get-url", "origin"]) do
      {:ok, url} -> "origin (#{String.trim(url)})"
      _ -> "origin, which #{root} does not have yet"
    end
  end

  defp why(root, push) do
    case {Land.mirror(root), push} do
      {{:error, :push, detail}, _} -> detail
      {:ok, true} -> "`push` is true, so the last push itself failed"
      {:ok, false} -> "`loop: [push: false]` in `.gatehouse.exs` keeps them local"
      {:ok, nil} -> "set `push: true` in the host profile or `loop:` of `.gatehouse.exs`"
    end
  end

  defp recorded(root, commits) do
    root
    |> landings("false")
    |> Ash.Query.filter(fragment("(?->>'merge') = ANY(?)", data, ^commits))
    |> Ash.Query.select([:data])
    |> Ash.read!()
    |> Enum.map(& &1.data["merge"])
  end

  defp landings(root, pushed) do
    Ash.Query.filter(
      Event,
      repo_root == ^root and kind in ^@kinds and fragment("(?->>'pushed') = ?", data, ^pushed)
    )
  end
end
