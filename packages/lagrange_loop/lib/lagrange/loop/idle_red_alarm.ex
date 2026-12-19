defmodule Lagrange.Loop.IdleRedAlarm do
  @moduledoc """
  The idle-red alarm of the loop host (`coding-loop/FR-356`, design D8). A
  `red` or `lost` row of the verdict stream, or an open inbox item for the
  orchestrator that no row stands for, that has stood 15 minutes while
  nothing works on the repository (no run in flight, no queued heavy run,
  no open fix lane) raises an alert through the host's alert channel: once,
  then once an hour while it stands. A row stops standing when a later
  green row of the same gate lands; an item, when it is answered. An open
  `no_output` item (`coding-loop/FR-580`) stands busy or not: it is sent
  when first seen, then once an hour while it stays open.

  Each check also pings the dead-man check at most every five minutes, so
  a reactor that stops is reported by the check's own grace, not by the
  host. The alarm keys (the row or item id) and the last ping live in the
  reactor's state file beside its acted keys.

  `opts[:now]`, `opts[:send]` (`alert -> :ok | {:error, reason}`),
  `opts[:ping]` (`-> :ok | {:error, reason}`) and `opts[:busy]` (`root ->
  boolean`, a queued heavy run or an open fix lane) are injected; by
  default the send and the ping are the alerting role's script that
  `LAGRANGE_REACT_ALERT` names, retried three times with backoff.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Inbox, VerdictReact, Verdicts}

  @idle 15 * 60
  @repeat 60 * 60
  @ping 5 * 60

  @type alert :: %{key: String.t(), text: String.t()}

  @doc """
  One check for the repository at `opts[:root]` over the stream at
  `opts[:stream]`; the alerts sent.
  """
  @spec check(keyword()) :: [alert()]
  def check(opts) do
    root = Keyword.fetch!(opts, :root)
    path = opts[:stream] || Verdicts.path()
    state_path = opts[:state] || path <> ".react"
    now = opts[:now] || DateTime.utc_now()
    rows = Verdicts.read(path)
    state = VerdictReact.state(state_path)
    standing = standing(rows) ++ items(root, rows)
    idle? = not in_flight?(rows) and not busy?(opts, root, rows, state)

    {alarms, sent} =
      Enum.reduce(standing, {%{}, []}, fn %{key: key, since: since} = a, {alarms, sent} ->
        last = get_in(state, ["alarms", key])

        cond do
          a[:always] != true and (not idle? or DateTime.diff(now, since) < @idle) ->
            {keep(alarms, key, last), sent}

          last && DateTime.diff(now, parse(last)) < @repeat ->
            {Map.put(alarms, key, last), sent}

          sender(opts).(a) == :ok ->
            {Map.put(alarms, key, iso(now)), [a | sent]}

          true ->
            {keep(alarms, key, last), sent}
        end
      end)

    state = Map.put(state, "alarms", alarms)
    state = ping(opts, state, now)
    VerdictReact.save!(state_path, state)
    Enum.reverse(sent)
  end

  @doc "What stands for the repository at `root` over the stream at `path`, read-only."
  @spec standing(Path.t(), Path.t()) :: [alert()]
  def standing(root, path) do
    rows = Verdicts.read(path)

    for a <- standing(rows) ++ items(root, rows),
        do: %{key: a.key, since: iso(a.since), text: a.text}
  end

  defp keep(alarms, _key, nil), do: alarms
  defp keep(alarms, key, last), do: Map.put(alarms, key, last)

  # Red and lost rows with no later green row of their gate and repository.
  defp standing(rows) do
    finished = Verdicts.finished(rows)

    finished
    |> Enum.with_index()
    |> Enum.filter(fn {row, i} ->
      row["status"] in ["red", "lost"] and
        not Enum.any?(Enum.drop(finished, i + 1), fn later ->
          later["status"] == "green" and later["gate"] == row["gate"] and
            later["repo"] == row["repo"]
        end)
    end)
    |> Enum.map(fn {row, _} ->
      %{
        key: row["id"],
        since: parse(row["ended_at"]),
        text:
          "#{row["repo"]}: #{row["gate"]} #{row["status"]} on #{row["commit"]} has stood idle; " <>
            "failed #{Enum.join(row["failed"] || [], ", ")}; log #{row["log"]}"
      }
    end)
  end

  # Open items for the orchestrator that no row of the stream stands for.
  defp items(root, rows) do
    ids = MapSet.new(rows, & &1["id"])

    for item <- Inbox.items(root),
        item.addressee == "orchestrator",
        not MapSet.member?(ids, item.data["row"]),
        do: %{
          key: "item:" <> item.id,
          since: item.inserted_at,
          text: "#{root}: an item for the orchestrator waits unanswered: #{item.reason}",
          always: item.kind == "no_output"
        }
  end

  # A started row with no verdict row of its run: a run in flight.
  defp in_flight?(rows) do
    ended = MapSet.new(Verdicts.finished(rows), & &1["run"])
    Enum.any?(rows, &(&1["row"] == "started" and not MapSet.member?(ended, &1["run"])))
  end

  defp busy?(opts, root, rows, state) do
    case opts[:busy] do
      nil -> VerdictReact.working?(root, rows, state)
      busy -> busy.(root)
    end
  end

  defp ping(opts, state, now) do
    last = state["pinged"]

    if is_nil(last) or DateTime.diff(now, parse(last)) >= @ping do
      case (opts[:ping] || (&alerting_ping/0)).() do
        :ok -> Map.put(state, "pinged", iso(now))
        _ -> state
      end
    else
      state
    end
  end

  defp sender(opts), do: opts[:send] || (&alerting_send/1)

  defp alerting_send(%{key: key, text: text}),
    do: retry(["send", "critical", "verdict:" <> key, text], 3)

  defp alerting_ping,
    do: retry(["ping", Lagrange.Env.get("LAGRANGE_REACT_PING_SLUG") || "lagrange-react"], 3)

  defp retry(args, tries) do
    case Lagrange.Env.get("LAGRANGE_REACT_ALERT") do
      cmd when cmd in [nil, ""] ->
        {:error, "no alert channel on this host: LAGRANGE_REACT_ALERT is unset"}

      cmd ->
        Enum.reduce_while(1..tries, {:error, :untried}, fn n, _ ->
          case Lagrange.Loop.Spawn.cmd(cmd, args, stderr_to_stdout: true, deadline: 300_000) do
            {_, 0} ->
              {:halt, :ok}

            {out, status} ->
              if n < tries, do: Process.sleep(1000 * Integer.pow(2, n - 1))
              {:cont, {:error, "#{cmd} exited #{status}: #{String.slice(out, -300, 300)}"}}
          end
        end)
    end
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp parse(nil), do: DateTime.from_unix!(0)
  defp parse(%DateTime{} = t), do: t

  defp parse(text) do
    case DateTime.from_iso8601(text) do
      {:ok, t, _} -> t
      _ -> DateTime.from_unix!(0)
    end
  end

  defp iso(t), do: t |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
