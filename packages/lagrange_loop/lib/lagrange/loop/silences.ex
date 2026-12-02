defmodule Lagrange.Loop.Silences do
  @moduledoc """
  The watch's items for the silences of a loop host: a change that waits
  long for a slot keeps one `slot_wait` item (`coding-loop/FR-590`), and a
  steward without passes one `steward_silent` item (`coding-loop/FR-591`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.Pause
  alias Lagrange.Loop.Store.Event

  @ends ["slot_taken", "slot_timeout", "loop_ended"]

  @doc """
  Keeps one `slot_wait` item per change whose live loop waits for a slot
  and whose slot waits since its last task commit add up past
  `health: [slot_wait_minutes:]`, and closes the others. `tick` holds
  `:live` (`%{loop, changes, holds}`) and `:now`. The open items' keys.
  """
  @spec slot_wait(Path.t(), map(), keyword()) :: [String.t()]
  def slot_wait(root, tick, config) do
    minutes = config[:health][:slot_wait_minutes]
    waiting = if minutes, do: Enum.reject(tick.live, &Map.get(&1, :holds, true)), else: []
    live = MapSet.new(tick.live, & &1.loop.id)

    keys =
      for l <- waiting,
          change <- l.changes,
          {ms, last} = waited(root, change, tick.now),
          last != nil and ms >= minutes * 60_000,
          uniq: true,
          do: open_slot_wait(root, config, {change, l.loop, last, ms}, live)

    Inbox.close(root, "slot_wait:", keys)
    keys
  end

  # The milliseconds `change` waited for slots since its last converged task,
  # a wait still open counting up to `now`, and its newest `slot_waiting`.
  defp waited(root, change, now) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind in ["slot_waiting", "slot_taken", "slot_timeout"] or
          (kind == "verdict" and change == ^change)
      )
      |> Ash.read!()

    since =
      for(
        e <- events,
        e.kind == "verdict",
        e.data["verdict"] == "converged",
        do: e.inserted_at
      )
      |> Enum.max(DateTime, fn -> nil end)

    waits =
      events
      |> Enum.filter(
        &(&1.kind == "slot_waiting" and change in (&1.data["changes"] || []) and
            after?(&1.inserted_at, since))
      )
      |> Enum.sort_by(& &1.inserted_at, DateTime)

    ends = ends(root, events, waits)
    total = Enum.reduce(waits, 0, &(&2 + span(&1, ends, now)))
    {total, List.last(waits)}
  end

  defp ends(_root, _events, []), do: []

  defp ends(root, events, waits) do
    ids = Enum.map(waits, & &1.loop_id)

    ended =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "loop_ended" and loop_id in ^ids)
      |> Ash.read!()

    (Enum.filter(events, &(&1.kind in @ends and &1.loop_id in ids)) ++ ended)
    |> Enum.sort_by(& &1.inserted_at, DateTime)
  end

  # One wait: the `waited_ms` its `slot_taken` gives, else up to the loop's
  # next end, else up to `now`.
  defp span(wait, ends, now) do
    case Enum.find(
           ends,
           &(&1.loop_id == wait.loop_id and after?(&1.inserted_at, wait.inserted_at))
         ) do
      %{kind: "slot_taken", data: %{"waited_ms" => ms}} when is_integer(ms) -> ms
      %{inserted_at: at} -> max(DateTime.diff(at, wait.inserted_at, :millisecond), 0)
      nil -> max(DateTime.diff(now, wait.inserted_at, :millisecond), 0)
    end
  end

  defp after?(_at, nil), do: true
  defp after?(at, since), do: DateTime.compare(at, since) == :gt

  defp open_slot_wait(root, config, {change, loop, wait, ms}, live) do
    key = "slot_wait:" <> change

    holders =
      for h <- wait.data["holders"] || [],
          do: %{"loop" => h["loop"], "live" => MapSet.member?(live, h["loop"])}

    named =
      Enum.map_join(holders, "; ", fn h ->
        "loop #{String.slice(h["loop"], 0, 8)} (#{if h["live"], do: "live", else: "not live"})"
      end)

    reason =
      "#{change} has waited #{div(ms, 60_000)} minutes for a slot of #{wait.data["pool"]} " <>
        "(#{wait.data["size"]} slots) in loop #{String.slice(loop.id, 0, 8)}; held by " <>
        if(named == "", do: "nobody", else: named)

    data = %{
      "change" => change,
      "loop" => loop.id,
      "size" => wait.data["size"],
      "pool" => wait.data["pool"],
      "holders" => holders,
      "waited_ms" => ms
    }

    Inbox.alert(root, config, %{
      kind: "slot_wait",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "mix lagrange.loop status",
      key: key,
      data: data
    })

    key
  end

  @steward_unit "lagrange-steward.service"

  @doc """
  Keeps one `steward_silent` item while the profile names the steward, the
  steward is not held and its newest `steward_pass` is older than
  `health: [steward_silent_minutes:]` (nil: six times the profile's
  period), and closes it otherwise. `opts`: `:profile`, `:path` (where
  `systemctl` and `journalctl` are found) and `:unit` (default
  `#{@steward_unit}`). `:silent` or `:quiet`.
  """
  @spec steward_silent(Path.t(), map(), keyword(), keyword()) :: :silent | :quiet
  def steward_silent(root, tick, config, opts \\ []) do
    key = "steward_silent:" <> root
    every = steward_every(opts[:profile])
    minutes = every && (config[:health][:steward_silent_minutes] || every * 6)
    last = minutes && last_pass()

    if minutes && Pause.held(root) == nil &&
         (last == nil or DateTime.diff(tick.now, last.inserted_at) >= minutes * 60) do
      open_steward_silent(root, config, key, last, opts)
      Inbox.close(root, "steward_silent:", [key])
      :silent
    else
      Inbox.close(root, "steward_silent:")
      :quiet
    end
  end

  defp steward_every(%{steward: steward}) when is_list(steward), do: steward[:every_minutes]
  defp steward_every(_profile), do: nil

  # Only the steward writes `steward_pass`, under its own checkout's path, into
  # the database of the account whose profile names it.
  defp last_pass do
    Event
    |> Ash.Query.filter(kind == "steward_pass")
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> List.first()
  end

  defp open_steward_silent(root, config, key, last, opts) do
    unit = opts[:unit] || @steward_unit
    path = opts[:path] || System.get_env("PATH", "")
    at = if last, do: last.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    result = unit_result(unit, path)
    tail = journal(unit, path, config[:health][:tail_lines] || 40)

    reason =
      "the steward made no pass since #{at || "never"}; its unit #{unit} last read " <>
        "#{result}; the end of its journal:\n#{tail}"

    Inbox.alert(root, config, %{
      kind: "steward_silent",
      addressee: "orchestrator",
      reason: reason,
      evidence: "journalctl -u #{unit}",
      key: key,
      data: %{"last_pass" => at || "never", "unit" => unit, "result" => result, "tail" => tail}
    })
  end

  defp unit_result(unit, path) do
    case cmd("systemctl", ["show", "-p", "Result", "-p", "ExecMainStatus", unit], path) do
      {:ok, out} ->
        out |> String.split("\n", trim: true) |> Enum.join(", ")

      {:error, text} ->
        text
    end
  end

  defp journal(unit, path, lines) do
    case cmd("journalctl", ["-u", unit, "-n", to_string(lines), "--no-pager"], path) do
      {:ok, out} -> String.trim_trailing(out)
      {:error, text} -> text
    end
  end

  defp cmd(name, args, path) do
    exe =
      case :os.find_executable(String.to_charlist(name), String.to_charlist(path)) do
        false -> name
        found -> List.to_string(found)
      end

    case System.cmd(exe, args, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, code} -> {:error, "unavailable: #{name} exited #{code}: #{String.trim(out)}"}
    end
  rescue
    e in ErlangError -> {:error, "unavailable: #{name}: #{Exception.message(e)}"}
  end
end
