defmodule Lagrange.Loop.Stalls do
  @moduledoc """
  The retry of a stalled change once its base moved (`coding-loop/FR-476`
  to `coding-loop/FR-479`). For each approved change whose newest code
  loop, refused and orphaned loops aside, ended `stalled`, `held/4` reads
  a head: the stalled loop, its task and finding, the base the stall saw,
  the run of identical stalls and the case, `:moved` (the tick may start
  it again), `:cooling`, `:unmoved` or `:final`, with the wait line and
  the dependants' blocker text. A head past its retries is `:final` until
  its base moves (`coding-loop/FR-570`). `alert/3` keeps the person item
  of each final head.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Inbox, Spend}
  alias Lagrange.Loop.Store.{Event, Loop}

  @typedoc "One stalled change's head."
  @type head :: %{
          change: String.t(),
          loop: struct(),
          task: String.t() | nil,
          finding: String.t(),
          base: String.t() | nil,
          tree: String.t() | nil,
          at: DateTime.t(),
          count: pos_integer(),
          retry: pos_integer(),
          of: non_neg_integer(),
          case: :moved | :cooling | :unmoved | :final,
          line: String.t(),
          blocker: String.t()
        }

  @doc """
  The heads of the `approved` changes of `root` whose newest code loop
  stalled, read against the base commit `commit` of ref `base`, at
  `tick.now` under the `tick.health` settings (`stall_retries:`,
  `stall_cooldown_minutes:`).
  """
  @spec held(Path.t(), {String.t(), String.t() | nil}, [String.t()], %{
          now: DateTime.t(),
          health: keyword()
        }) :: %{String.t() => head()}
  def held(root, {base, commit}, approved, %{now: now, health: health}) do
    {loops, orphaned, stalls} = read(root)
    parked = MapSet.new(Inbox.waiting(root), & &1.change)

    settings = %{
      retries: health[:stall_retries] || 2,
      cooldown: health[:stall_cooldown_minutes] || 30
    }

    tick = %{base: base, commit: commit, now: now}

    for change <- approved,
        ls = Enum.filter(loops, &(change in &1.changes and not MapSet.member?(orphaned, &1.id))),
        [newest | _] <- [ls],
        newest.outcome == :stalled,
        stall = stalls[newest.id],
        stall != nil,
        into: %{} do
      count = ls |> identical(stalls, stall) |> length()
      head = head(root, change, newest, stall, count, settings)
      {change, decide(head, tick, moved?(head, root, commit), MapSet.member?(parked, change))}
    end
  end

  # The code loops of `root` newest first, refused ones aside, the orphaned
  # loop ids and the stall verdict of each stalled loop.
  defp read(root) do
    loops =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        (kind == "code" or is_nil(kind)) and (is_nil(outcome) or outcome != :refused)
      )
      |> Ash.read!()

    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind in ["orphaned", "verdict"])
      |> Ash.read!()

    orphaned = for e <- events, e.kind == "orphaned", into: MapSet.new(), do: e.loop_id

    stalls =
      for e <- events,
          e.kind == "verdict",
          e.data["verdict"] == "stalled",
          into: %{},
          do: {e.loop_id, e}

    {loops, orphaned, stalls}
  end

  # `coding-loop/FR-478`: the newest loops that stalled on the stall's task
  # with its finding's shape, up to the first other loop.
  defp identical(loops, stalls, stall) do
    key = key(stall)
    Enum.take_while(loops, &(&1.outcome == :stalled and key(stalls[&1.id]) == key))
  end

  defp key(nil), do: nil
  defp key(stall), do: {stall.data["task"], Spend.shape(stall.data["reason"] || "")}

  defp head(root, change, loop, stall, count, settings) do
    base = stall.data["base"] || loop.commit

    %{
      change: change,
      loop: loop,
      task: stall.data["task"],
      finding: stall.data["reason"] || "",
      base: base,
      tree: stall.data["tree"] || Git.tree(root, base, change),
      at: stall.inserted_at,
      count: count,
      retry: count,
      of: settings.retries,
      cooldown: settings.cooldown
    }
  end

  @doc """
  The case of `head` for the tick `tick` (`:base`, `:commit`, `:now`),
  given whether its base `moved?` and whether a run of the change is
  `parked?` on an answer, with the wait line and the blocker text
  (`coding-loop/FR-476`, `coding-loop/FR-479`).
  """
  @spec decide(map(), map(), boolean(), boolean()) :: head()
  def decide(head, tick, moved?, parked?) do
    run = String.slice(head.loop.id, 0, 8)
    short = String.slice(head.base || "", 0, 8)
    of = "(retry #{head.retry} of #{head.of})"
    until = DateTime.add(head.at, head.cooldown * 60)

    {kind, text} =
      cond do
        head.count > head.of and not moved? ->
          {:final,
           "stalled #{head.of} of #{head.of}; asks a person; retries when #{tick.base} moves past #{short}"}

        parked? ->
          {:unmoved, "stalled; a run of it waits on an answer #{of}"}

        not moved? ->
          {:unmoved, "stalled; retries when #{tick.base} moves past #{short} #{of}"}

        DateTime.compare(tick.now, until) == :lt ->
          at = until |> DateTime.truncate(:second) |> DateTime.to_iso8601()
          {:cooling, "stalled; retries at #{at} #{of}"}

        true ->
          {:moved, "stalled; retries now #{of}"}
      end

    Map.merge(head, %{
      case: kind,
      line: "its loop #{run} #{text}",
      blocker: "whose loop #{run} #{text}"
    })
  end

  # `coding-loop/FR-476`: the base contains the stall's base and differs from
  # it, or the change's directory differs from what the stall saw.
  defp moved?(%{base: nil}, _root, _commit), do: false
  defp moved?(_head, _root, nil), do: false

  defp moved?(head, root, commit) do
    (commit != head.base and Git.ancestor?(root, head.base, commit)) or
      Git.tree(root, commit, head.change) != head.tree
  end

  @doc """
  Keeps one person item for each final head of `heads` and closes the
  other `stalled:` items (`coding-loop/FR-478`).
  """
  @spec alert(Path.t(), keyword() | nil, %{String.t() => head()}) :: :ok
  def alert(root, config, heads) do
    keys =
      for {change, %{case: :final} = head} <- heads do
        run = String.slice(head.loop.id, 0, 8)
        key = "stalled:#{change}:#{head.loop.id}"
        first = head.finding |> String.split("\n", trim: true) |> List.first("")

        Inbox.alert(root, config, %{
          kind: "stalled",
          addressee: "person",
          change: change,
          task: head.task,
          key: key,
          reason:
            "task #{head.task} stalled #{head.count} times, #{head.of} of #{head.of} retries used: #{first}. " <>
              "Run it by hand with mix lagrange.loop run #{change} --from #{run}",
          evidence: "mix lagrange.loop log #{run}"
        })

        key
      end

    Inbox.close(root, "stalled:", keys)
  end
end
