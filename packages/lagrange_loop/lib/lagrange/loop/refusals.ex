defmodule Lagrange.Loop.Refusals do
  @moduledoc """
  The backoff of an identical refused start (`coding-loop/FR-312`): a
  refused loop is keyed by its change, its kind, the tree of
  `openspec/changes/<change>/` at its base commit and the shape of its
  reasons (`Lagrange.Loop.Spend.shape/1`). While the newest loop of a
  change and kind is refused, the watch does not start it again before
  `backoff/1` of the identical refusals in a row has passed, unless the
  change tree at the commit it reads differs. From the second identical
  refusal one inbox item tells the orchestrator. A refused loop with no
  `refused_start` event is not keyed and holds its change only while the
  watch reads the commit it started from (`coding-loop/FR-015`). A change
  gone from both the refused commit and the commit the watch reads is held
  with no retry until it is back (`coding-loop/FR-10176`). Refusals before
  the newest `runtime` event, a move of the running code, the pin or the
  settings (`Lagrange.Loop.Runtime`), hold nothing (`coding-loop/FR-10246`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Inbox, Runtime, Spend}
  alias Lagrange.Loop.Store.{Event, Loop}

  @first 15 * 60
  @cap 4 * 3600

  @doc """
  The wait after `n` identical refusals in a row, in seconds: 15 minutes
  doubled per refusal, at most 4 hours.
  """
  @spec backoff(pos_integer()) :: pos_integer()
  def backoff(n) when n >= 1, do: min(@first * Integer.pow(2, min(n - 1, 16)), @cap)

  @doc "The key of a refused `loop` of `change` with `reasons`: `{change, kind, tree, shape}`."
  @spec key(Path.t(), struct(), String.t(), [String.t()]) :: tuple()
  def key(root, loop, change, reasons),
    do: {change, loop.kind || "code", Git.tree(root, loop.commit, change), shape(reasons)}

  @doc """
  The refused heads of `root` by `{change, kind}`: maps with `:loop`,
  `:key`, `:count`, `:reasons`, `:at`, `:until`, `:reason` and `:held`,
  where `held` is whether the watch reading `commit` at `now` waits.
  """
  @spec held(Path.t(), String.t(), DateTime.t()) :: %{{String.t(), String.t()} => map()}
  def held(root, commit, now) do
    since = with %{inserted_at: at} <- Runtime.last(root), do: at

    reasons =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "refused_start" and not is_nil(loop_id))
      |> after_runtime(since)
      |> Ash.read!()
      |> Map.new(&{&1.loop_id, {List.wrap(&1.data["reasons"]), &1.inserted_at}})

    loops =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> after_runtime(since)
      |> Ash.read!()

    for l <- loops, c <- l.changes, reduce: %{} do
      acc -> Map.update(acc, {c, l.kind || "code"}, [l], &[l | &1])
    end
    |> Enum.flat_map(fn {{change, _kind} = id, ls} ->
      ls = Enum.sort_by(ls, & &1.inserted_at, {:desc, DateTime})

      case head(root, change, ls, reasons) do
        nil -> []
        h -> [{id, entry(root, change, commit, now, h)}]
      end
    end)
    |> Map.new()
  end

  # coding-loop/FR-10246: a refusal before the running code or the settings last changed holds nothing.
  defp after_runtime(query, nil), do: query
  defp after_runtime(query, since), do: Ash.Query.filter(query, inserted_at > ^since)

  defp head(_root, _change, [%{outcome: :refused} = newest | _], reasons)
       when not is_map_key(reasons, newest.id),
       do: %{loop: newest, key: nil, count: 1, reasons: [], at: newest.inserted_at}

  defp head(root, change, [%{outcome: :refused} = newest | _] = ls, reasons) do
    {texts, at} = Map.fetch!(reasons, newest.id)
    key = key(root, newest, change, texts)

    count =
      ls
      |> Enum.take_while(fn l ->
        l.outcome == :refused and
          key(root, l, change, elem(Map.get(reasons, l.id, {[], nil}), 0)) == key
      end)
      |> length()

    %{loop: newest, key: key, count: count, reasons: texts, at: at}
  end

  defp head(_root, _change, _ls, _reasons), do: nil

  # A refused loop with no `refused_start` event is not keyed: it holds its
  # change only while the watch reads the commit it started from
  # (`coding-loop/FR-015`).
  defp entry(_root, _change, commit, _now, %{key: nil} = h) do
    reason =
      "its #{h.loop.kind || "code"} start #{String.slice(h.loop.id, 0, 8)} was refused at " <>
        "the commit the watch reads; it starts again once the base moves"

    Map.merge(h, %{until: nil, held: h.loop.commit == commit, reason: reason})
  end

  defp entry(root, change, commit, _now, %{key: {_, kind, nil, _}} = h) do
    reason =
      "its #{kind} start #{String.slice(h.loop.id, 0, 8)} was refused: its change no longer " <>
        "exists; the watch does not start it again"

    Map.merge(h, %{until: nil, held: Git.tree(root, commit, change) == nil, reason: reason})
  end

  defp entry(root, change, commit, now, h) do
    {_, kind, tree, _} = h.key
    until = DateTime.add(h.at, backoff(h.count))
    held = Git.tree(root, commit, change) == tree and DateTime.compare(now, until) == :lt
    first = h.reasons |> Enum.join("\n") |> String.split("\n") |> List.first("")

    reason =
      "its #{kind} start #{String.slice(h.loop.id, 0, 8)} was refused: #{first}; " <>
        "#{h.count} identical refusals in a row, the watch starts it again at " <>
        (until |> DateTime.truncate(:second) |> DateTime.to_iso8601())

    Map.merge(h, %{until: until, held: held, reason: reason})
  end

  @doc """
  Keeps one open item for the orchestrator per change and kind of
  `heads` (from `held/3`) refused twice or more in a row with one key,
  its reason revised to the latest count, and closes the other
  `refused:` items.
  """
  @spec alert(Path.t(), keyword() | nil, map()) :: :ok
  def alert(root, config, heads) do
    keys =
      for {{change, kind}, h} <- heads, h.key != nil, h.count >= 2 do
        key = "refused:#{change}:#{kind}"

        attrs = %{
          kind: "refused",
          addressee: "orchestrator",
          change: change,
          reason:
            "#{change}'s #{kind} start was refused #{h.count} times in a row with the same " <>
              "reason: " <> Enum.join(h.reasons, "; "),
          evidence: "mix lagrange.loop log #{String.slice(h.loop.id, 0, 8)}",
          key: key
        }

        Inbox.alert(root, config, attrs)
        Inbox.revise(root, key, attrs.reason)
        key
      end

    Inbox.close(root, "refused:", keys)
  end

  defp shape(reasons), do: reasons |> Enum.join("\n") |> Spend.shape()
end
