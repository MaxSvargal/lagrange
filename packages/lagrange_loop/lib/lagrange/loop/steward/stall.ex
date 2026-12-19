defmodule Lagrange.Loop.Steward.Stall do
  @moduledoc """
  The steward's stall alert: over the last hour of the watches of one
  repository, a finish-park reason repeated three times or more, a landing
  ratio under its floor with converged runs waiting, a seat under a quarter
  of its target while changes are startable, or task commits under
  `loop: [output_floor:]` while loops run. What holds is one `alert` item
  for the orchestrator kept under the repository's name and keyed
  `stall:REPO`, its reason the top cause with its count and the command
  that clears it; it closes once nothing holds.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, Loop, Setting}

  @window_s 3600
  @land_floor 0.8
  @output_floor 3
  @repeats 3
  @parks 500
  @tick "watch_tick:"

  @type cause :: %{cause: String.t(), count: non_neg_integer(), act: String.t()}

  @doc """
  Opens, revises or closes the stall item of `repo` at `now` over the
  watches whose checkouts are of `repo`; the causes that hold, top first.
  """
  @spec check(String.t(), keyword() | nil, DateTime.t()) :: [cause()]
  def check(repo, config, now) do
    key = "stall:" <> repo

    case causes(watches(repo), config || [], now) do
      [] ->
        Inbox.close(repo, key)
        []

      [top | _] = causes ->
        reason =
          Enum.map_join(causes, "; also: ", &"#{&1.cause} (#{&1.count}); act: #{&1.act}")

        data = %{"cause" => top.cause, "count" => top.count, "act" => top.act}

        attrs = %{
          kind: "alert",
          addressee: "orchestrator",
          key: key,
          reason: "stalled flow: " <> reason,
          evidence: "mix lagrange.loop status",
          data: data
        }

        if Inbox.alert(repo, config, attrs) == :open,
          do: Inbox.revise(repo, key, attrs.reason, data)

        causes
    end
  end

  # The causes over `watches`, `{root, startable changes}`, top first.
  defp causes([], _config, _now), do: []

  defp causes(watches, config, now) do
    roots = Enum.map(watches, &elem(&1, 0))
    since = DateTime.add(now, -@window_s)
    ready = watches |> Enum.map(&elem(&1, 1)) |> Enum.sum()

    Enum.reject(
      [
        parks(roots, since),
        land(roots, since),
        seat(roots, since, ready),
        output(roots, since, config[:output_floor] || @output_floor)
      ],
      &is_nil/1
    )
  end

  defp watches(repo) do
    for %{key: @tick <> root, value: value} <-
          Setting |> Ash.Query.filter(like(key, ^(@tick <> "%"))) |> Ash.read!(),
        Repository.name(root) == repo do
      case JSON.decode(value || "") do
        {:ok, %{"ready" => n}} when is_integer(n) -> {root, n}
        _ -> {root, 0}
      end
    end
  end

  defp events(roots, kinds, since) do
    Event
    |> Ash.Query.filter(repo_root in ^roots and kind in ^kinds and inserted_at >= ^since)
  end

  defp parks(roots, since) do
    events(roots, ["finish_parked"], since)
    |> Ash.Query.select([:data])
    |> Ash.Query.limit(@parks)
    |> Ash.read!()
    |> Enum.frequencies_by(&park_reason/1)
    |> Enum.max_by(&elem(&1, 1), fn -> {nil, 0} end)
    |> case do
      {reason, n} when n >= @repeats ->
        %{
          cause: "#{n} finish parks in 1 h for one reason: #{reason}",
          count: n,
          act:
            "fix that cause, then `mix lagrange.loop resume --change CHANGE` for each parked " <>
              "change `mix lagrange.loop inbox` lists"
        }

      _ ->
        nil
    end
  end

  defp park_reason(%{data: data}) do
    (data["reason"] || "none given") |> String.split("\n") |> hd() |> String.slice(0, 160)
  end

  defp land(roots, since) do
    converged = Ash.count!(events(roots, ["closed"], since))
    landed = Ash.count!(events(roots, ["landed", "task_landed"], since))

    if converged > landed and landed < @land_floor * converged do
      %{
        cause:
          "landing: #{landed} landed of #{converged} converged in 1 h, under the floor of #{@land_floor}",
        count: converged - landed,
        act:
          "land the converged runs or clear what holds them; `mix lagrange.loop status` names them"
      }
    end
  end

  defp seat(_roots, _since, 0), do: nil

  defp seat(roots, since, ready) do
    ticks =
      events(roots, [Lagrange.Loop.Seat.kind()], since)
      |> Ash.Query.filter(fragment("(?->>'target') IS NOT NULL", data))

    kept =
      Ash.Query.filter(
        ticks,
        fragment("(?->>'running')::int * 4 >= (?->>'target')::int", data, data)
      )

    with false <- Ash.exists?(kept),
         [%{data: last}] <-
           ticks |> Ash.Query.sort(seq: :desc) |> Ash.Query.limit(1) |> Ash.read!() do
      idle = Enum.max_by(last["idle"] || %{}, &elem(&1, 1), fn -> {"none named", 0} end)

      %{
        cause:
          "the seat ran under a quarter of its target for 1 h: #{last["running"]} of " <>
            "#{last["target"]}, mostly #{elem(idle, 0)}, while #{ready} changes are startable",
        count: last["target"] - last["running"],
        act: "clear the idle cause `mix lagrange.loop status` names on its Seat: line"
      }
    else
      _ -> nil
    end
  end

  defp output(roots, since, floor) do
    running? =
      Loop |> Ash.Query.filter(repo_root in ^roots and is_nil(outcome)) |> Ash.exists?()

    commits =
      events(roots, ["closed"], since)
      |> Ash.Query.filter(fragment("coalesce(?->>'commit', '') <> ''", data))
      |> Ash.count!()

    if running? and commits < floor do
      %{
        cause: "output: #{commits} task commits in 1 h, under the floor of #{floor}",
        count: commits,
        act:
          "read `mix lagrange.loop status` (its output: and Gate time: lines) and clear what " <>
            "keeps the coder turns from a task commit"
      }
    end
  end
end
