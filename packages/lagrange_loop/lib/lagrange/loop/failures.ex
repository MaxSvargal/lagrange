defmodule Lagrange.Loop.Failures do
  @moduledoc """
  The retry of a failed change (`coding-loop/FR-665`). For each approved
  change whose newest code loop, refused, orphaned and slot-timed-out loops
  aside, ended `failed` outside a platform crash (`coding-loop/FR-325`
  restarts those), `held/4` reads a head: the failed loop, the failed loops
  in a row, and the case, `:due` (the tick may start it again), `:waiting`
  or `:final`, with the wait line and the dependants' blocker text. A
  failure is due once the base moved past the loop's commit or
  `failed_retry_hours:` passed since its last event, at most
  `failed_retries:` times in a row. `alert/3` keeps the person item of each
  final head.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Crashes, Git, Inbox}
  alias Lagrange.Loop.Store.{Event, Loop}

  @typedoc "One failed change's head."
  @type head :: %{
          change: String.t(),
          loop: struct(),
          at: DateTime.t(),
          count: pos_integer(),
          of: non_neg_integer(),
          hours: non_neg_integer(),
          case: :due | :waiting | :final,
          line: String.t(),
          blocker: String.t()
        }

  @doc """
  The heads of the `approved` changes of `root` whose newest code loop
  failed, read against the base commit `commit` of ref `base`, at
  `tick.now` under the `tick.health` settings (`failed_retries:`,
  `failed_retry_hours:`).
  """
  @spec held(Path.t(), {String.t(), String.t() | nil}, [String.t()], %{
          now: DateTime.t(),
          health: keyword()
        }) :: %{String.t() => head()}
  def held(root, {base, commit}, approved, %{now: now, health: health}) do
    {loops, aside} = read(root)

    platform =
      for {id, e} <- Crashes.events(root), Crashes.platform?(e), into: MapSet.new(), do: id

    failed? = &(&1.outcome == :failed and not MapSet.member?(platform, &1.id))

    newest =
      for change <- approved,
          [loop | _] = ls <- [Enum.filter(loops, &(change in &1.changes and &1.id not in aside))],
          failed?.(loop),
          into: %{},
          do: {change, {loop, ls |> Enum.take_while(failed?) |> length()}}

    last = last_events(root, for({_, {loop, _}} <- newest, do: loop.id))
    tick = %{base: base, now: now}

    Map.new(newest, fn {change, {loop, count}} ->
      head = %{
        change: change,
        loop: loop,
        at: last[loop.id] || loop.inserted_at,
        count: count,
        of: health[:failed_retries] || 1,
        hours: health[:failed_retry_hours] || 6
      }

      {change, decide(head, tick, moved?(root, loop.commit, commit))}
    end)
  end

  # The code loops of `root` newest first, refused ones aside, and the ids of
  # those orphaned or timed out in a slot wait, which `Lagrange.Loop.Watch`
  # starts again on their own path.
  defp read(root) do
    loops =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        (kind == "code" or is_nil(kind)) and (is_nil(outcome) or outcome != :refused)
      )
      |> Ash.read!()

    aside =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["orphaned", "slot_timeout"])
      |> Ash.read!()
      |> MapSet.new(& &1.loop_id)

    {loops, aside}
  end

  defp last_events(_root, []), do: %{}

  defp last_events(root, ids) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(loop_id in ^ids)
    |> Ash.read!()
    |> Enum.group_by(& &1.loop_id, & &1.inserted_at)
    |> Map.new(fn {id, ats} -> {id, Enum.max(ats, DateTime)} end)
  end

  @doc """
  The case of `head` for the tick `tick` (`:base`, `:now`), given whether
  its base `moved?`, with the wait line and the blocker text
  (`coding-loop/FR-665`).
  """
  @spec decide(map(), map(), boolean()) :: head()
  def decide(%{count: count, of: retries} = head, tick, moved?)
      when is_integer(count) and is_integer(retries) do
    run = String.slice(head.loop.id, 0, 8)
    of = "(retry #{head.count} of #{head.of})"
    until = DateTime.add(head.at, head.hours * 3600)

    {kind, text} =
      cond do
        count > retries ->
          {:final,
           "failed #{head.count} times in a row, #{head.of} of #{head.of} retries used; " <>
             "the watch does not start it again until mix lagrange.loop resume --change #{head.change} hands it back"}

        moved? or DateTime.compare(tick.now, until) != :lt ->
          {:due, "retries now #{of}"}

        true ->
          {:waiting,
           "retries when #{moves(tick.base, head.loop.commit)} or at #{iso(until)} #{of}"}
      end

    ended = "loop #{run} ended failed at #{iso(head.at)}; #{text}"
    Map.merge(head, %{case: kind, line: "its " <> ended, blocker: "whose " <> ended})
  end

  defp moves(base, nil), do: "#{base} moves on"
  defp moves(base, commit), do: "#{base} moves past #{String.slice(commit, 0, 8)}"

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp moved?(_root, nil, _commit), do: false
  defp moved?(_root, _from, nil), do: false

  defp moved?(root, from, commit),
    do: from != commit and Git.ancestor?(root, from, commit)

  @doc """
  Keeps one person item for each final head of `heads` and closes the
  other `failed:` items (`coding-loop/FR-665`).
  """
  @spec alert(Path.t(), keyword() | nil, %{String.t() => head()}) :: :ok
  def alert(root, config, heads) do
    keys =
      for {change, %{case: :final} = head} <- heads do
        run = String.slice(head.loop.id, 0, 8)
        key = "failed:#{change}:#{head.loop.id}"

        Inbox.alert(root, config, %{
          kind: "failed",
          addressee: "person",
          change: change,
          key: key,
          reason:
            "its loops failed #{head.count} times in a row, #{head.of} of #{head.of} retries used; " <>
              "the watch no longer starts it: run it by hand with mix lagrange.loop run #{change} --from #{run}",
          evidence: "mix lagrange.loop log #{run}"
        })

        key
      end

    Inbox.close(root, "failed:", keys)
    :ok
  end
end
