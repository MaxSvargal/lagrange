defmodule Lagrange.Loop.Inbox do
  @moduledoc """
  What waits on a decision and on whom (`coding-loop/FR-037`,
  `coding-loop/FR-054`): parked runs' asks, the loop's own questions and
  notices, planned drafts waiting for approval, and the approved changes
  the watch leaves waiting with their reason. `digest/4` builds the idle
  report once per base commit (`coding-loop/FR-025`), and `notify/3` runs
  the product's `on_wait` command (`coding-loop/FR-010`). `withdraw/3`
  ends the asks of tasks the picker now skips (`coding-loop/FR-248`).
  `wait/4` blocks until a new item opens, keeping the wait marker the
  `Stop` hook reads (`coding-loop/FR-756`).
  """
  @moduledoc tier: :internal

  import Ash.Expr, only: [expr: 1]
  require Ash.Query
  require Logger

  alias Gatehouse.OpenSpec.Tasks, as: TaskLines
  alias Lagrange.Loop.HealthPass.Units
  alias Lagrange.Loop.{Causes, Config, Git, Spend, Steward, Tasks}
  alias Lagrange.Loop.Store.{Event, Hold, InboxCursor, Item, Loop, LoopMove, TaskRun}

  @fields ~w(kind addressee change task reason evidence key data)a

  @lapsed "claim_lapsed:"
  @void "ask:closed:"
  @machine_state ~r/^(no free slot of [^:]+|held by loop [^;]+|waiting on the claim held by .+|the machine's limit|waiting: share|waiting: the seat's target|waiting behind .+|.*held for a usage limit)/
  @retained ~w(wait notice run_ended oom_killed)
  @retention_s 48 * 3600
  @orphan_s 30 * 60
  @gone_s 7 * 86_400

  @doc """
  Opens an item unless one with the same `key` is open; a repeat counts on
  the open one (`seen/2`). The item.
  """
  @spec open(Path.t(), map()) :: struct()
  def open(root, attrs) do
    key = attrs[:key]

    existing =
      if key,
        do:
          Item
          |> Ash.Query.for_read(:keyed, %{repo_root: root, key: key})
          |> Ash.Query.filter(is_nil(closed_at))
          |> Ash.read_first!()

    if existing,
      do: seen(existing),
      else:
        Ash.create!(
          Item,
          Map.merge(%{repo_root: root, data: %{}}, Map.take(attrs, @fields)),
          action: :open
        )
  end

  @doc """
  Counts one more raise of the open `item` in its `seen` and
  `last_seen_at` (`coding-loop/FR-10300`), with `reason` when given; the item.
  """
  @spec seen(struct(), String.t() | nil) :: struct()
  def seen(item, reason \\ nil),
    do: Ash.update!(item, %{reason: reason || item.reason}, action: :seen)

  @doc "Counts one more raise on each open item of `ids`, in one update."
  @spec seen_all([String.t()]) :: :ok
  def seen_all([]), do: :ok

  def seen_all(ids) do
    Item
    |> Ash.Query.filter(id in ^ids)
    |> Ash.bulk_update!(:seen, %{}, strategy: :atomic, return_errors?: true)

    :ok
  end

  @doc """
  Closes as `expired` (`closed_as`) every open `wait`, `notice`, `run_ended` and
  `oom_killed` item opened before `now` less 48 hours, in one update; how many (`coding-loop/FR-10303`).
  """
  @spec expire(DateTime.t()) :: non_neg_integer()
  def expire(now \\ DateTime.utc_now()) do
    since = DateTime.add(now, -@retention_s)

    Item
    |> Ash.Query.filter(kind in ^@retained and is_nil(closed_at) and inserted_at < ^since)
    |> close_all(:expire)
  end

  @doc """
  Closes as `cleared` (`closed_as`) every open, undecided item whose condition is
  over at `now`, whoever it is addressed to, in one update; how many
  (`coding-loop/FR-12431`). A `hold:overdue` item whose hold was lifted; a `raised`
  item no run waits on or whose usage limit reset; an alert on a failed unit the
  collector's file no longer lists. A `failed`, `run_ended`, lapsed-claim,
  `harness:delivery:` or `harness:finish:` item whose change had a later run,
  answer or landing, or is archived at the `HEAD` of `root` for a checkout of
  its repository; a `run_ended` or lapsed-claim item with a newer open item of
  its kind (`coding-loop/FR-12295`). A notice that the ask of an ended run was
  closed (`void_key/1`), by the same rules, read from when the ask was raised.
  """
  @spec clear(Path.t(), DateTime.t()) :: non_neg_integer()
  def clear(root, now \\ DateTime.utc_now()) do
    read_at = DateTime.utc_now()
    now = DateTime.to_iso8601(now)
    holds = Hold |> Ash.Query.for_read(:active) |> Ash.read!() |> Enum.map(& &1.id)

    asked =
      TaskRun
      |> Ash.Query.filter(state == :waiting and not is_nil(ask))
      |> Ash.read!()
      |> Enum.map(&fold_key/1)

    archived = root |> archived("HEAD") |> Enum.map(&change_name/1)
    repository = Steward.Repository.name(root)

    moved =
      expr(
        kind in ["failed", "run_ended"] or like(key, ^(@lapsed <> "%")) or
          like(key, "harness:delivery:%") or like(key, "harness:finish:%") or
          like(key, ^(@void <> "%"))
      )

    moved_on =
      expr(
        exists(
          Loop,
          repo_root == parent(repo_root) and parent(change) in changes and
            (is_nil(outcome) or outcome != :refused) and
            inserted_at > parent(inserted_at) and
            (is_nil(parent(last_seen_at)) or inserted_at > parent(last_seen_at))
        ) or
          exists(
            Event,
            repo_root == parent(repo_root) and change == parent(change) and
              kind in ["answered", "landed", "task_landed"] and
              inserted_at > parent(inserted_at) and
              (is_nil(parent(last_seen_at)) or inserted_at > parent(last_seen_at))
          )
      )

    reset =
      expr(
        fragment(
          "(substring(? from '^(\\?:the ask \")\\?limit refused: .* until ([0-9-]{10}T[0-9:.]+Z)'))::timestamptz <= (?::text)::timestamptz",
          reason,
          ^now
        )
      )

    checkouts =
      Item
      |> Ash.Query.filter(^moved and is_nil(closed_at) and change in ^archived)
      |> Ash.Query.distinct(:repo_root)
      |> Ash.read!()
      |> Enum.map(& &1.repo_root)
      |> Enum.filter(&(Steward.Repository.name(&1) == repository))

    gone = gone_units()

    Item
    |> Ash.Query.filter(
      is_nil(closed_at) and is_nil(decision) and inserted_at <= ^read_at and
        (id in ^gone or
           (kind == "hold:overdue" and fragment("?->>'hold'", data) not in ^holds) or
           (kind == "raised" and (key not in ^asked or ^reset)) or
           (^moved and ((change in ^archived and repo_root in ^checkouts) or ^moved_on)) or
           (like(key, ^(@void <> "%")) and
              (^reset or
                 exists(
                   Item,
                   id ==
                     fragment(
                       "(substring(? from '^ask:closed:([0-9a-f-]{36})$'))::uuid",
                       parent(key)
                     ) and ^moved_on
                 ))) or
           ((kind == "run_ended" or like(key, ^(@lapsed <> "%"))) and
              exists(
                Item,
                repo_root == parent(repo_root) and change == parent(change) and
                  kind == parent(kind) and is_nil(closed_at) and
                  (kind == "run_ended" or like(key, ^(@lapsed <> "%"))) and
                  inserted_at > parent(inserted_at)
              )))
    )
    |> close_all(:clear)
  end

  # The open alerts on a failed unit that the file they were read from no longer lists.
  defp gone_units do
    alerts =
      Item
      |> Ash.Query.filter(
        kind == "alert" and is_nil(closed_at) and is_nil(decision) and like(key, "alert:unit:%")
      )
      |> Ash.read!()

    listed = Map.new(alerts, &{&1.evidence, Units.failed_families(&1.evidence)})

    for %{key: "alert:unit:" <> unit} = item <- alerts,
        [_scope, family] <- [String.split(unit, ":", parts: 2)],
        families = listed[item.evidence],
        family not in families,
        do: item.id
  end

  @doc "The key of the one open item on the lapsed claim of `change`."
  @spec lapse_key(String.t()) :: String.t()
  def lapse_key(change), do: @lapsed <> change

  @doc "The key of the notice that the ask item `id` was closed with its ended run."
  @spec void_key(String.t()) :: String.t()
  def void_key(id), do: @void <> id

  @doc "Closes the lapsed-claim items of `root` whose change is in `claimed`; how many."
  @spec reclaimed(Path.t(), [String.t()]) :: non_neg_integer()
  def reclaimed(root, claimed) do
    Item
    |> Ash.Query.filter(
      repo_root == ^root and is_nil(closed_at) and is_nil(decision) and
        like(key, ^(@lapsed <> "%")) and change in ^claimed
    )
    |> close_all(:clear)
  end

  defp close_all(query, action) do
    case Ash.count!(query) do
      0 ->
        0

      n ->
        Ash.bulk_update!(query, action, %{}, strategy: :atomic, return_errors?: true)
        n
    end
  end

  @doc """
  Opens an item like `open/2` and, only when no open item has its key,
  runs `on_wait` with the item's kind, change, reason and data: `:new` or
  `:open`.
  """
  @spec alert(Path.t(), keyword() | nil, map()) :: :new | :open
  def alert(root, config, attrs) do
    if open(root, attrs).seen > 1 do
      :open
    else
      announce(root, config, attrs)
      :new
    end
  end

  @doc "Runs `on_wait` for the item `attrs` with its kind, change, reason and data."
  @spec announce(Path.t(), keyword() | nil, map()) :: :ok | {:error, term()}
  def announce(root, config, attrs) do
    notify(root, config, %{
      "kind" => attrs.kind,
      "change" => attrs[:change],
      "reason" => attrs.reason,
      "data" => attrs[:data] || %{}
    })
  end

  @doc """
  Keeps open exactly the items of `root` keyed under `prefix` that `wanted`
  names (`coding-loop/FR-10010`): one read of the open items, the missing
  ones opened in one insert, a differing reason revised, every other item
  under `prefix` closed in one update. The wanted items that were not open.
  """
  @spec sync(Path.t(), String.t(), [map()]) :: [map()]
  def sync(root, prefix, wanted) do
    open =
      root
      |> rows()
      |> Enum.filter(&(is_binary(&1.key) and String.starts_with?(&1.key, prefix)))
      |> Enum.group_by(& &1.key)

    wanted = Enum.uniq_by(wanted, & &1.key)
    new = Enum.reject(wanted, &Map.has_key?(open, &1.key))

    if new != [] do
      new
      |> Enum.map(&Map.merge(%{repo_root: root, data: %{}}, Map.take(&1, @fields)))
      |> Ash.bulk_create!(Item, :open,
        batch_size: length(new),
        stop_on_error?: true,
        return_errors?: true
      )
    end

    for %{key: key, reason: reason} = row <- wanted, [item | _] <- [open[key] || []] do
      changes = row[:data]["changes"]

      cond do
        changes && changes != item.data["changes"] ->
          Ash.update!(item, %{reason: reason, data: row.data}, action: :fold)

        item.reason != reason ->
          Ash.update!(item, %{reason: reason}, action: :revise)

        true ->
          :ok
      end
    end

    keep = MapSet.new(wanted, & &1.key)

    stale =
      for {key, [first | rest]} <- open,
          item <- if(MapSet.member?(keep, key), do: rest, else: [first | rest]),
          do: item.id

    if stale != [],
      do:
        Item
        |> Ash.Query.filter(id in ^stale)
        |> Ash.bulk_update!(:close, %{}, strategy: :atomic, return_errors?: true)

    new
  end

  @doc """
  Blocks until an item for `addressee` (any when nil) opens in `root` that
  was not open at the start, or `seconds` pass (`coding-loop/FR-756`).
  Meanwhile `gatehouse/orchestrator-wait-<session>` under the git common
  directory holds this process id; it goes when the wait ends.
  """
  @spec wait(Path.t(), String.t() | nil, non_neg_integer(), String.t() | nil) :: :item | :timeout
  def wait(root, addressee, seconds, session) do
    marker = wait_marker(root, session)
    if marker, do: File.mkdir_p!(Path.dirname(marker))
    if marker, do: File.write!(marker, System.pid() <> "\n")
    known = MapSet.new(for i <- items(root), addressee in [nil, i.addressee], do: i.id)
    deadline = System.monotonic_time(:millisecond) + seconds * 1000

    try do
      await(root, addressee, known, deadline)
    after
      if marker, do: File.rm(marker)
    end
  end

  defp await(root, addressee, known, deadline) do
    cond do
      Enum.any?(
        items(root),
        &(addressee in [nil, &1.addressee] and not MapSet.member?(known, &1.id))
      ) ->
        :item

      System.monotonic_time(:millisecond) >= deadline ->
        :timeout

      true ->
        Process.sleep(min(1000, max(deadline - System.monotonic_time(:millisecond), 0)))
        await(root, addressee, known, deadline)
    end
  end

  @doc "The wait marker of `session` in `root`, or nil outside a git checkout."
  @spec wait_marker(Path.t(), String.t() | nil) :: Path.t() | nil
  def wait_marker(root, session) do
    name = if session in [nil, ""], do: "orchestrator-wait", else: "orchestrator-wait-" <> session

    case Lagrange.Loop.Git.run(root, ["rev-parse", "--path-format=absolute", "--git-common-dir"]) do
      {:ok, common} -> Path.join([String.trim(common), "gatehouse", name])
      _ -> nil
    end
  end

  @doc """
  The open items of `root`, oldest first, and the open steward digest items
  (`coding-loop/FR-516`, design D3) and health alerts (`coding-loop/FR-1617`)
  kept under the name of the repository `root` is a checkout of.
  """
  @spec items(Path.t()) :: [struct()]
  def items(root) do
    name = Steward.Repository.name(root)

    digests =
      if name == root,
        do: [],
        else: Enum.filter(rows(name), &(&1.kind in ["steward", "alert"]))

    Enum.sort_by(rows(root) ++ digests, & &1.inserted_at, DateTime)
  end

  @doc """
  Blocks up to `seconds` until an item addressed to the orchestrator opens in
  `items(root)` that was not open at the call (`coding-loop/FR-1617`), polling
  every `opts[:poll_ms]` (default 5000); the new items, or `[]` at the end.
  """
  @spec wait(Path.t(), non_neg_integer(), keyword()) :: [struct()]
  def wait(root, seconds, opts \\ []) do
    seen = MapSet.new(items(root), & &1.id)
    until = System.monotonic_time(:millisecond) + seconds * 1000
    waited(root, seen, until, opts[:poll_ms] || 5000)
  end

  defp waited(root, seen, until, poll) do
    new = for i <- items(root), i.addressee == "orchestrator", i.id not in seen, do: i
    left = until - System.monotonic_time(:millisecond)

    cond do
      new != [] ->
        new

      left <= 0 ->
        []

      true ->
        Process.sleep(min(poll, left))
        waited(root, seen, until, poll)
    end
  end

  @doc """
  Blocks up to `seconds` until an item addressed to `addressee` opens or
  changes after the cursor of `opts[:client]` (default `default`), prints
  nothing itself and moves the cursor past the items it returns
  (`coding-loop/FR-1618`). The cursor is a store row, so a new session with
  the same client reads from where the last call stopped; a client with no
  cursor starts from the items open now, and `from_start: true` from none.
  A wait that times out returns `[]` and leaves the cursor. Reads every
  `opts[:poll_ms]` (default 15000). `critical: true` keeps the critical
  items only; the orchestrator also reads the person's under a delegation.
  """
  @spec wait_from(Path.t(), String.t(), non_neg_integer(), keyword()) :: [struct()]
  def wait_from(root, addressee, seconds, opts \\ []) do
    client = opts[:client] || "default"
    poll = opts[:poll_ms] || 15_000
    until = System.monotonic_time(:millisecond) + seconds * 1000
    mine = mine(root, addressees(root, addressee), opts[:critical])

    seen =
      cond do
        opts[:from_start] -> put_cursor(root, addressee, client, %{})
        cursor = read_cursor(root, addressee, client) -> cursor.seen
        true -> put_cursor(root, addressee, client, fingerprints(mine))
      end

    waited_from(root, {addressee, opts[:critical]}, client, seen, until, poll)
  end

  @doc """
  The addressees whose items `addressee` reads in `root`: the person's too
  for the orchestrator while the person delegates to it (`coding-loop/FR-10302`).
  """
  @spec addressees(Path.t(), String.t() | nil) :: [String.t() | nil]
  def addressees(root, "orchestrator"),
    do:
      if(Lagrange.Loop.Decide.delegation(root),
        do: ["orchestrator", "person"],
        else: ["orchestrator"]
      )

  def addressees(_root, addressee), do: [addressee]

  defp mine(root, addressees, critical) do
    for i <- items(root),
        i.addressee in addressees,
        !critical or i.severity == "critical",
        do: i
  end

  defp waited_from(root, {addressee, critical}, client, seen, until, poll) do
    open = mine(root, addressees(root, addressee), critical)
    new = Enum.reject(open, &(seen[&1.id] == fingerprint(&1)))
    left = until - System.monotonic_time(:millisecond)

    cond do
      new != [] ->
        kept = if critical, do: seen, else: Map.take(seen, Enum.map(open, & &1.id))
        put_cursor(root, addressee, client, Map.merge(kept, fingerprints(new)))
        new

      left <= 0 ->
        []

      true ->
        Process.sleep(min(poll, left))
        waited_from(root, {addressee, critical}, client, seen, until, poll)
    end
  end

  defp fingerprint(item),
    do: :erlang.phash2({item.reason, item.data, item.addressee})

  defp fingerprints(items), do: Map.new(items, &{&1.id, fingerprint(&1)})

  defp read_cursor(root, addressee, client) do
    InboxCursor
    |> Ash.Query.filter(repo_root == ^root and addressee == ^addressee and client == ^client)
    |> Ash.read_first!()
  end

  defp put_cursor(root, addressee, client, seen) do
    Ash.create!(
      InboxCursor,
      %{repo_root: root, addressee: addressee, client: client, seen: seen},
      action: :put
    )

    seen
  end

  @doc "The open items kept under `repo_root` exactly, oldest first."
  @spec rows(String.t()) :: [struct()]
  def rows(repo_root),
    do: Item |> Ash.Query.for_read(:in_repo, %{repo_root: repo_root}) |> Ash.read!()

  @doc "The open item keyed `key` in `root`, or nil."
  @spec keyed(Path.t(), String.t()) :: struct() | nil
  def keyed(root, key), do: root |> rows() |> Enum.find(&(&1.key == key))

  @doc "Rewrites the reason of the open item keyed `key` in `root` when it differs."
  @spec revise(Path.t(), String.t(), String.t()) :: :ok
  def revise(root, key, reason) do
    for item <- rows(root),
        item.key == key,
        item.reason != reason,
        do: Ash.update!(item, %{reason: reason}, action: :revise)

    :ok
  end

  @doc "Rewrites the reason and the data of the open item keyed `key` in `root` when either differs."
  @spec revise(Path.t(), String.t(), String.t(), map()) :: :ok
  def revise(root, key, reason, data) do
    for item <- rows(root),
        item.key == key,
        item.reason != reason or item.data != data,
        do: Ash.update!(item, %{reason: reason, data: data}, action: :fold)

    :ok
  end

  @doc "Addresses the open item keyed `key` in `root` to the person."
  @spec escalate(Path.t(), String.t()) :: :ok
  def escalate(root, key) do
    for item <- rows(root),
        item.key == key,
        item.addressee != "person",
        do: Ash.update!(item, %{}, action: :escalate)

    :ok
  end

  @doc "Closes every open item of `root` whose key starts with `prefix` and is not in `keep`."
  @spec close(Path.t(), String.t(), [String.t()]) :: :ok
  def close(root, prefix, keep \\ []) do
    for item <- rows(root),
        is_binary(item.key),
        String.starts_with?(item.key, prefix),
        item.key not in keep,
        do: Ash.update!(item, %{}, action: :close)

    :ok
  end

  @doc """
  Records the watch's waiting approved changes as items addressed to the
  orchestrator, closing the ones that no longer wait, through `sync/3`: one per
  machine state with the count and the `"changes"` that wait on it
  (`coding-loop/FR-12419`), and one per change for any other reason.
  """
  @spec waits(Path.t(), [{String.t(), String.t()}]) :: :ok
  def waits(root, waiting) do
    {shared, own} = Enum.split_with(waiting, fn {_change, reason} -> machine_state(reason) end)

    own =
      for {change, reason} <- own, do: %{change: change, reason: reason, key: "wait:#{change}"}

    shared =
      for {state, [{_, reason} | _] = group} <-
            Enum.group_by(shared, fn {_change, reason} -> machine_state(reason) end) do
        changes = group |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.sort()

        %{
          reason: "#{length(changes)} changes: #{reason}",
          key: "wait:state:#{state}",
          data: %{"changes" => changes}
        }
      end

    sync(
      root,
      "wait:",
      Enum.map(shared ++ own, &Map.merge(&1, %{kind: "wait", addressee: "orchestrator"}))
    )

    :ok
  end

  defp machine_state(reason) do
    case Regex.run(@machine_state, reason) do
      [state | _] -> state
      nil -> nil
    end
  end

  @doc "The machine states changes of `root` wait on, one line each with the count (`coding-loop/FR-12419`)."
  @spec state_lines(Path.t()) :: [String.t()]
  def state_lines(root) do
    for %{kind: "wait", data: %{"changes" => _}} = item <- rows(root), do: "  " <> item.reason
  end

  @doc """
  Keeps one item per change of `rows`, the watch's rows, that starts without
  a dependency the person deferred by scope, naming each with its hold,
  through `sync/3` (`coding-loop/FR-10464`).
  """
  @spec starts_without(Path.t(), [map()]) :: :ok
  def starts_without(root, rows) do
    sync(
      root,
      "starts_without:",
      for(
        %{starts_without: deps} = row when deps != %{} <- rows,
        do: %{
          kind: "starts_without",
          addressee: "orchestrator",
          change: row.id,
          reason:
            Enum.map_join(deps, "; ", fn {dep, hold} ->
              "starts without #{dep}: #{dep} deferred by the owner, #{hold}"
            end),
          key: "starts_without:" <> row.id
        }
      )
    )

    :ok
  end

  @doc """
  Every item that waits on a decision in `root`, oldest first, each a map
  with `:id` (the short id that acts on it: the run's for an ask, the item's
  for an item, the change's for a draft; `coding-loop/FR-2063`),
  `:addressee`, `:kind`, `:severity`, `:change`, `:task`, `:reason` and
  `:evidence`; `rows` are the base's changes as the watch reads them.
  """
  @spec entries(Path.t(), [map()]) :: [map()]
  def entries(root, rows) do
    items = items(root)
    folds = for item <- items, item.kind == "raised", into: %{}, do: {item.key, item}

    newest =
      for group <- groups(root), do: Enum.sort_by(group, & &1.inserted_at, {:desc, DateTime})

    addressees = Lagrange.Loop.Decide.addressees(root, Enum.map(newest, &hd/1))

    asks =
      for [run | others] = group <- newest do
        reason =
          if others == [],
            do: TaskRun.asked(run),
            else:
              "#{TaskRun.asked(run)} (#{length(group)} runs wait on this ask; also " <>
                Enum.map_join(others, ", ", &String.slice(&1.id, 0, 8)) <>
                "; one answer settles all)"

        fold = folds[fold_key(run)]
        reason = reason <> raised_note(fold) <> person_note(fold)

        run_short = String.slice(run.id, 0, 8)

        %{
          id: run_short,
          addressee: addressees[run.id],
          kind: if(scr?(run.ask), do: "change_request", else: "ask"),
          severity: "normal",
          change: run.change,
          task: run.task,
          reason: reason,
          evidence: "loop #{String.slice(run.loop_id, 0, 8)}; mix lagrange.loop log #{run_short}"
        }
      end

    drafts =
      for r <- rows, r.state == :awaiting_approval do
        %{
          id: r.id,
          addressee: if(r.person == [], do: "orchestrator", else: "person"),
          kind: "approval",
          severity: "normal",
          change: r.id,
          task: nil,
          reason:
            if(r.person == [],
              do: "a planned draft waits for approval",
              else:
                "a planned draft waits for the person's approval: it " <>
                  Enum.join(r.person, "; ")
            ),
          evidence: "openspec/changes/#{r.id}/proposal.md"
        }
      end

    own =
      for item <- items, item.kind not in ["digest", "raised"] do
        %{
          id: String.slice(item.id, 0, 8),
          addressee: item.addressee,
          kind: item.kind,
          severity: item.severity,
          change: item.change,
          task: item.task,
          reason: item.reason,
          evidence: item.evidence
        }
      end

    asks ++ own ++ drafts
  end

  # The waiting runs of `root` with no recorded answer (`coding-loop/FR-433`)
  # grouped by change, task and ask shape (`coding-loop/FR-313`), oldest group
  # first.
  defp groups(root) do
    root
    |> Lagrange.Loop.Causes.open()
    |> Enum.filter(&(is_binary(&1.ask) and &1.kind != "harness"))
    |> Enum.group_by(&group_key/1)
    |> Map.values()
    |> Enum.sort_by(
      fn runs -> Enum.min_by(runs, & &1.inserted_at, DateTime).inserted_at end,
      DateTime
    )
  end

  @doc "The waiting runs of `root`, oldest first."
  @spec waiting(Path.t()) :: [struct()]
  def waiting(root) do
    TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(state == :waiting)
    |> Ash.read!()
  end

  @doc "The waiting runs of `root` that hold their tasks: a stopped loop's hold none (`coding-loop/FR-397`)."
  @spec holding(Path.t()) :: [struct()]
  def holding(root) do
    runs = waiting(root)
    loops = Enum.map(runs, & &1.loop_id)

    stopped =
      Loop
      |> Ash.Query.filter(id in ^loops and outcome == :stopped)
      |> Ash.read!()
      |> MapSet.new(& &1.id)

    Enum.reject(runs, &(&1.loop_id in stopped))
  end

  defp group_key(run) do
    case Causes.cause_shape(run.ask) do
      nil -> {run.change, run.task, run.ask && Spend.shape(run.ask)}
      cause -> {nil, nil, cause}
    end
  end

  @doc """
  Folds the ask of the just parked `run` into the open item of its change,
  task and ask shape (`coding-loop/FR-363`): the first raise opens it, each
  later one counts it in `raised` and moves `last_raised`, so a repeat is
  one item however many runs raised it. The item.
  """
  @spec raised(struct()) :: struct()
  def raised(run) do
    key = fold_key(run)
    at = DateTime.to_iso8601(DateTime.utc_now())

    case Enum.find(items(run.repo_root), &(&1.key == key)) do
      nil ->
        open(run.repo_root, %{
          kind: "raised",
          addressee: if(scr?(run.ask), do: "person", else: "orchestrator"),
          change: run.change,
          task: run.task,
          reason: TaskRun.asked(run),
          key: key,
          data: %{"raised" => 1, "first_raised" => at, "last_raised" => at, "run" => run.id}
        })

      item ->
        data =
          Map.merge(item.data, %{
            "raised" => (item.data["raised"] || 1) + 1,
            "last_raised" => at,
            "run" => run.id
          })

        Ash.update!(item, %{reason: TaskRun.asked(run), data: data}, action: :fold)
    end
  end

  @doc """
  The waiting runs of `root` that are the person's, with the reason and the
  file or question each one asks (`coding-loop/FR-037`): the same item the
  inbox and `on_wait` read. An answered run leaves.
  """
  @spec person_runs(Path.t()) :: [String.t()]
  def person_runs(root) do
    folds = for %{data: %{"person_reason" => _}} = i <- items(root), into: %{}, do: {i.key, i}

    for run <- waiting(root), item = folds[fold_key(run)] do
      "run #{String.slice(run.id, 0, 8)} #{run.change} #{run.task}: #{TaskRun.asked(run)}" <>
        person_note(item)
    end
  end

  @doc """
  Tells the person once why the waiting `run` is theirs (`coding-loop/FR-010`):
  the reason goes on the ask's open item, so the inbox shows it, and `on_wait`
  gets the run, its task, its ask, the reason and `path`, the change request's
  file. The same reason again tells nothing.
  """
  @spec tell_person(struct(), keyword() | nil, String.t(), Path.t() | nil) ::
          :ok | {:error, term()}
  def tell_person(run, config, reason, path \\ nil) do
    item = Enum.find(items(run.repo_root), &(&1.key == fold_key(run)))

    if item && item.data["person_reason"] == reason do
      :ok
    else
      if item,
        do: Ash.update!(item, %{data: Map.put(item.data, "person_reason", reason)}, action: :fold)

      notify(run.repo_root, config, %{
        "kind" => if(scr?(run.ask), do: "change_request", else: "ask"),
        "run" => run.id,
        "change" => run.change,
        "task" => run.task,
        "ask" => TaskRun.asked(run),
        "reason" => reason,
        "path" => path
      })
    end
  end

  @doc """
  Closes the fold item of `run`'s ask once no run of its change, task and
  shape still waits: the ask was answered or withdrawn.
  """
  @spec settled(struct()) :: :ok
  def settled(run) do
    key = group_key(run)

    fold = fold_key(run)

    if not Enum.any?(waiting(run.repo_root), &(&1.id != run.id and group_key(&1) == key)),
      do:
        for(
          item <- items(run.repo_root),
          item.key == fold,
          do: Ash.update!(item, %{}, action: :close)
        )

    :ok
  end

  defp fold_key(run) do
    {change, task, shape} = group_key(run)
    "raised:#{change}:#{task}:#{:erlang.phash2(shape)}"
  end

  defp raised_note(%{data: %{"raised" => n, "last_raised" => at}}) when is_integer(n) and n > 1,
    do: " (raised #{n} times, last at #{at})"

  defp raised_note(_item), do: ""

  defp person_note(%{data: %{"person_reason" => reason}}), do: " (for the person: #{reason})"
  defp person_note(_item), do: ""

  defp scr?(ask), do: is_binary(ask) and String.starts_with?(ask, "change request filed:")

  @doc """
  Withdraws each waiting run of `root` whose task, read under `tree`, the
  picker now skips (`coding-loop/FR-248`): the run ends with the ask
  `withdrawn: REASON` and a `skipped` event records the reason. The
  withdrawn runs. `:defined` is `tree`'s Mix tasks, passed to
  `Lagrange.Loop.Tasks.pick/3` (`coding-loop/FR-417`). `:roadmap` is
  `tree`'s, else built once for every run (`coding-loop/FR-2233`).
  """
  @spec withdraw(Path.t(), Path.t(), keyword()) :: [struct()]
  def withdraw(root, tree, opts \\ []) do
    stale = withdraw_superseded(root)
    runs = waiting(root)

    held =
      case runs |> Enum.map(& &1.change) |> Enum.uniq() do
        [] ->
          %{}

        changes ->
          pick =
            opts
            |> Keyword.take([:defined])
            |> Keyword.put(:roadmap, opts[:roadmap] || Gatehouse.OpenSpec.Roadmap.build(tree))

          Map.new(changes, &{&1, elem(Tasks.pick(tree, &1, pick), 1)})
      end

    stale ++
      for run <- runs,
          {task, reason} <- held[run.change],
          task.id == run.task,
          do: withdrawn(root, run, reason)
  end

  @doc """
  Withdraws each waiting run of `root` whose change has a newer code loop
  than the run's own, naming that loop (`coding-loop/FR-1946`); a loop
  refused at start supersedes nothing, and a run held on a wait with no ask
  lifts by itself instead (`coding-loop/FR-10234`). The withdrawn runs.
  """
  @spec withdraw_superseded(Path.t()) :: [struct()]
  def withdraw_superseded(root) do
    newest =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "code" and (is_nil(outcome) or outcome != :refused))
      |> Ash.read!()
      |> Enum.flat_map(fn l -> Enum.map(l.changes, &{&1, l}) end)
      |> Enum.reduce(%{}, fn {c, l}, acc ->
        Map.update(
          acc,
          c,
          l,
          &if(DateTime.after?(l.inserted_at, &1.inserted_at), do: l, else: &1)
        )
      end)

    for run <- waiting(root),
        is_binary(run.ask),
        match?(%{id: id} when id != run.loop_id, newest[run.change]),
        do:
          withdrawn(
            root,
            run,
            "its loop was superseded by loop #{String.slice(newest[run.change].id, 0, 8)}"
          )
  end

  @done "done on main at "

  @doc "Whether `reason` is `withdraw_done/2`'s."
  @spec done?(String.t()) :: boolean()
  def done?(reason), do: String.starts_with?(reason, @done)

  @doc """
  Withdraws each waiting run of `root` whose task is ticked, or whose
  change is archived, in the tasks files as they stand at `ref`, the
  mirror's `main` (`coding-loop/FR-738`), with the reason `done on main at
  SHA`, and closes the finish items of the changes archived there
  (`coding-loop/FR-12246`). A `ref` that cannot be read withdraws nothing
  and logs why. The withdrawn runs.
  """
  @spec withdraw_done(Path.t(), String.t()) :: [struct()]
  def withdraw_done(root, ref) do
    case Git.run(root, ["rev-parse", "--verify", "--quiet", ref <> "^{commit}"]) do
      {:ok, sha} ->
        runs = waiting(root)
        archived = archived(root, sha)
        close_archived(root, archived, String.slice(sha, 0, 7))

        done =
          for change <- Enum.uniq(Enum.map(runs, & &1.change)),
              into: %{},
              do: {change, done_in(root, sha, change, archived)}

        for run <- runs,
            done[run.change] == :all or run.task in List.wrap(done[run.change]),
            do: withdrawn(root, run, @done <> String.slice(sha, 0, 7))

      {:error, {_, out}} ->
        Logger.warning("no run withdrawn as done on main: #{ref} cannot be read: #{out}")
        []
    end
  end

  defp close_archived(root, archived, sha) do
    names = Enum.map(archived, &change_name/1)

    for %{key: "finish:" <> _} = item <- items(root),
        item.change in names,
        do: close_item(item, "its change is archived on main at #{sha}")
  end

  defp change_name(dir), do: String.replace(dir, ~r/^\d{4}-\d\d-\d\d-/, "")

  defp archived(root, sha) do
    case Git.run(root, ["ls-tree", "--name-only", sha, "openspec/changes/archive/"]) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> Enum.map(&Path.basename/1)
      {:error, _} -> []
    end
  end

  defp done_in(root, sha, change, archived) do
    if Enum.any?(archived, &(&1 == change or String.ends_with?(&1, "-" <> change))) do
      :all
    else
      case Git.run(root, ["show", "#{sha}:openspec/changes/#{change}/tasks.md"], trim: false) do
        {:ok, body} -> for %{box: :ticked, id: id} <- TaskLines.parse(body), id, do: id
        {:error, _} -> []
      end
    end
  end

  @doc """
  Withdraws the other waiting runs of `run`'s group (`coding-loop/FR-313`):
  its change and task with an ask of the shape of `ask`, each ending as
  `withdraw/3` ends a run, with the reason `answered through RUN`. The
  withdrawn runs.
  """
  @spec withdraw_group(Path.t(), struct(), String.t() | nil) :: [struct()]
  def withdraw_group(root, run, ask) do
    key = group_key(%{run | ask: ask})
    reason = "answered through #{String.slice(run.id, 0, 8)}"

    for other <- waiting(root),
        other.id != run.id,
        group_key(other) == key,
        do: withdrawn(root, other, reason)
  end

  @doc """
  The orphans of `root` (`coding-loop/FR-10466`): waiting runs with no ask
  and no hold whose loop ended over #{div(@orphan_s, 60)} minutes before `now`, so
  nothing will ever write their ask.
  """
  @spec orphans(Path.t(), DateTime.t()) :: [struct()]
  def orphans(root, now \\ DateTime.utc_now()) do
    quiet =
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(state == :waiting and (is_nil(ask) or ask == ""))
      |> Ash.read!()

    case quiet do
      [] ->
        []

      runs ->
        ended =
          Loop
          |> Ash.Query.filter(
            id in ^Enum.map(runs, & &1.loop_id) and not is_nil(outcome) and outcome != :running and
              (finished_at < ^DateTime.add(now, -@orphan_s) or
                 (is_nil(finished_at) and inserted_at < ^DateTime.add(now, -@orphan_s)))
          )
          |> Ash.Query.select([:id])
          |> Ash.read!()
          |> MapSet.new(& &1.id)

        held = MapSet.new(Lagrange.Loop.Blocked.held(root), &elem(&1, 0).id)
        for run <- runs, run.loop_id in ended, run.id not in held, do: run
    end
  end

  @doc "Withdraws the `orphans/2` of `root`, so their changes start again. The withdrawn runs."
  @spec withdraw_orphans(Path.t(), DateTime.t()) :: [struct()]
  def withdraw_orphans(root, now),
    do:
      for(
        run <- orphans(root, now),
        do: withdrawn(root, run, "it waited with no ask after its loop ended")
      )

  @doc "Closes the fold item of `run`'s ask, whatever else still waits on it."
  @spec unfold(struct()) :: :ok
  def unfold(run) do
    key = fold_key(run)
    for item <- items(run.repo_root), item.key == key, do: Ash.update!(item, %{}, action: :close)
    :ok
  end

  @doc """
  Withdraws each waiting run of `root` with no ask and no hold that recorded
  nothing for `after_s` seconds before `now`, so its change starts again;
  `false` withdraws none. The withdrawn runs.
  """
  @spec withdraw_askless(Path.t(), pos_integer() | false, DateTime.t()) :: [struct()]
  def withdraw_askless(_root, false, _now), do: []

  def withdraw_askless(root, after_s, now) do
    cutoff = DateTime.add(now, -after_s)

    quiet =
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        state == :waiting and (is_nil(ask) or ask == "") and inserted_at < ^cutoff
      )
      |> Ash.read!()

    recent =
      Event
      |> Ash.Query.filter(task_run_id in ^Enum.map(quiet, & &1.id) and inserted_at >= ^cutoff)
      |> Ash.Query.select([:task_run_id])
      |> Ash.read!()
      |> MapSet.new(& &1.task_run_id)

    case Enum.reject(quiet, &MapSet.member?(recent, &1.id)) do
      [] ->
        []

      runs ->
        held = MapSet.new(Lagrange.Loop.Blocked.held(root), &elem(&1, 0).id)
        reason = "it waited with no recorded ask for over #{div(after_s, 3600)} h"
        for run <- runs, run.id not in held, do: withdrawn(root, run, reason)
    end
  end

  @doc """
  Withdraws the waiting `run` as `withdraw/3` ends a run, with `reason`
  (`coding-loop/FR-524`). The withdrawn run.
  """
  @spec withdraw_run(Path.t(), struct(), String.t()) :: struct()
  def withdraw_run(root, run, reason), do: withdrawn(root, run, reason, %{})

  # `own` marks a withdrawal the platform decided, no failure of the change's
  # work whatever its reason reads (`coding-loop/FR-12496`).
  defp withdrawn(root, run, reason, mark \\ %{"own" => true}) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: "skipped",
        data: Map.merge(mark, %{"task" => run.task, "reason" => reason, "withdrawn" => run.id})
      },
      action: :record
    )

    run = Ash.update!(run, %{ask: "withdrawn: " <> reason}, action: :fault)
    LoopMove.settle_loop(run.loop_id)
    close_ask(root, run)
    run
  end

  @doc """
  Ends the waiting `run` `abandoned` with `reason` and closes its open ask
  (`coding-loop/FR-2237`); its loop is left to the caller to settle. The run.
  """
  @spec abandon_run(Path.t(), struct(), String.t()) :: struct()
  def abandon_run(root, run, reason) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: run.change,
        task: run.task,
        kind: "abandoned",
        data: %{"task" => run.task, "reason" => reason, "ask" => run.ask}
      },
      action: :record
    )

    run = Ash.update!(run, %{ask: "abandoned: " <> reason}, action: :abandon)
    close_ask(root, run)
    run
  end

  @doc """
  Ends `abandoned` each waiting run over #{div(@gone_s, 86_400)} days old whose host is gone:
  the directory of its loop's worktree, or without one its checkout, is not on this host,
  and an answer cannot take it up (`coding-loop/FR-2237`), as its kept work is not in `root`.
  A checkout other than `root` counts once it recorded nothing for as long. The runs.
  """
  @spec abandon_gone(Path.t(), DateTime.t()) :: [struct()]
  def abandon_gone(root, now \\ DateTime.utc_now()) do
    since = DateTime.add(now, -@gone_s)

    idle =
      Loop
      |> Ash.Query.filter(
        exists(TaskRun, loop_id == parent(id) and state == :waiting and inserted_at < ^since) and
          (repo_root == ^root or
             not exists(
               Event,
               repo_root == parent(repo_root) and kind != "abandoned" and inserted_at >= ^since
             ))
      )

    loops =
      for loop <- Ash.read!(idle), host_gone?(root, loop), into: %{}, do: {loop.id, loop}

    runs =
      TaskRun
      |> Ash.Query.filter(
        loop_id in ^Map.keys(loops) and state == :waiting and inserted_at < ^since
      )
      |> Ash.read!()

    ended =
      for run <- runs, loop = loops[run.loop_id], not kept?(root, run) do
        place = loop.worktree || run.repo_root
        reason = "its host is gone: #{place} is not here and neither is its kept work"
        abandon_run(run.repo_root, run, reason)
      end

    for run <- Enum.uniq_by(ended, & &1.loop_id), do: LoopMove.settle_loop(run.loop_id)
    ended
  end

  defp host_gone?(root, %{repo_root: root, worktree: nil}), do: false

  defp host_gone?(root, %{repo_root: root, worktree: worktree}),
    do: missing?(Path.dirname(worktree))

  defp host_gone?(_root, %{repo_root: other}), do: missing?(other)

  # A directory this account may not read is there.
  defp missing?(dir), do: match?({:error, e} when e in [:enoent, :enotdir], File.stat(dir))

  defp kept?(root, %{repo_root: root} = run),
    do: Git.commit(root, run.ref || "refs/heads/" <> run.branch) != nil

  defp kept?(_root, _run), do: false

  @doc """
  Why the run `run` can no longer take an answer (`coding-loop/FR-737`):
  `its run is gone` for `nil`, `its run was withdrawn: REASON` for a
  withdrawn run, else `its run is STATE`.
  """
  @spec ended(struct() | nil) :: String.t()
  def ended(nil), do: "its run is gone"

  def ended(%{state: :failed, ask: "withdrawn: " <> reason}),
    do: "its run was withdrawn: " <> reason

  def ended(%{state: :abandoned, ask: "abandoned: " <> reason}),
    do: "its run was abandoned: " <> reason

  def ended(%{state: state}), do: "its run is #{state}"

  @doc """
  Closes the open ask item of `run` in `root` with the reason its run can
  no longer take an answer, kept under `"closed"`. The reason.
  """
  @spec close_ask(Path.t(), struct()) :: String.t()
  def close_ask(root, run) do
    reason = ended(run)

    Item
    |> Ash.Query.filter(
      repo_root == ^root and target == ^("ask:" <> run.id) and is_nil(closed_at)
    )
    |> Ash.read!()
    |> Enum.each(&close_item(&1, reason))

    reason
  end

  @doc """
  Closes as `cleared` every open ask item whose run ended or is gone, in
  whatever checkout it was raised (`coding-loop/FR-12431`), with `ended/1`'s
  reason (`coding-loop/FR-737`). The closed items.
  """
  @spec close_ended() :: [struct()]
  def close_ended do
    items =
      Item
      |> Ash.Query.filter(
        is_nil(closed_at) and is_nil(decision) and fragment("? LIKE 'ask:%'", target)
      )
      |> Ash.read!()

    ids = Enum.map(items, fn %{target: "ask:" <> id} -> id end)
    runs = TaskRun |> Ash.Query.filter(id in ^ids) |> Ash.read!() |> Map.new(&{&1.id, &1})

    over =
      for %{target: "ask:" <> id} = item <- items,
          run <- [runs[id]],
          is_nil(run) or run.state not in [:waiting, :running],
          do: note_closed(item, ended(run))

    ids = Enum.map(over, & &1.id)
    if ids != [], do: Item |> Ash.Query.filter(id in ^ids) |> close_all(:clear)
    over
  end

  @doc "Closes the ask item `item` whose run `run`, or `nil` for a gone one, ended; the reason."
  @spec close_held(struct(), struct() | nil) :: String.t()
  def close_held(item, run) do
    reason = ended(run)
    close_item(item, reason)
    reason
  end

  @doc "Closes the open item `item`, its `reason` kept under `\"closed\"`."
  @spec close_item(struct(), String.t()) :: struct()
  def close_item(item, reason) do
    item |> note_closed(reason) |> Ash.update!(%{}, action: :close)
  end

  defp note_closed(item, reason) do
    Ash.update!(item, %{reason: item.reason, data: Map.put(item.data, "closed", reason)},
      action: :fold
    )
  end

  @doc """
  The idle digest of `commit` (`coding-loop/FR-025`): built and sent once
  per base commit, queued as a notice for the orchestrator, and passed to
  `on_wait` with the person's items and the orchestrator's count when
  either is not zero.
  """
  @spec digest(Path.t(), String.t(), [map()], keyword()) :: :sent | :already | :empty
  def digest(root, commit, rows, config) do
    key = "digest:" <> commit

    if Item |> Ash.Query.for_read(:keyed, %{repo_root: root, key: key}) |> Ash.read!() != [] do
      :already
    else
      entries = entries(root, rows) |> Enum.reject(&(&1.kind == "digest"))
      person = Enum.filter(entries, &(&1.addressee == "person"))
      orchestrator = Enum.count(entries, &(&1.addressee == "orchestrator"))
      close(root, "digest:", for(i <- items(root), Steward.Digest.key?(i.key), do: i.key))

      open(root, %{
        kind: "digest",
        addressee: "orchestrator",
        reason:
          "nothing can start at #{String.slice(commit, 0, 12)}: #{length(entries)} items wait",
        key: key,
        data: %{"commit" => commit, "items" => Enum.map(entries, &string_keys/1)}
      })

      if person != [] or orchestrator > 0 do
        notify(root, config, %{
          "kind" => "digest",
          "commit" => commit,
          "person" => Enum.map(person, &string_keys/1),
          "orchestrator" => orchestrator
        })

        :sent
      else
        :empty
      end
    end
  end

  defp string_keys(map), do: Map.new(map, fn {k, v} -> {to_string(k), v} end)

  @doc """
  Runs `on_wait` with `input` as JSON on its standard input. A failing
  command is a run event; with none configured it records nothing
  (`coding-loop/FR-010`). It never raises.
  """
  @spec notify(Path.t(), keyword() | nil, map()) :: :ok | {:error, term()}
  def notify(root, config, input) do
    config = config || Config.load(root)

    case config[:on_wait] do
      nil ->
        {:error, :missing}

      cmd ->
        result =
          Gatehouse.TempPath.with_path("loop-on-wait", ".json", fn file ->
            File.write!(file, JSON.encode!(input))

            Lagrange.Loop.Spawn.cmd("sh", ["-c", "( #{cmd} ) < \"$LOOP_ON_WAIT_INPUT\""],
              deadline: 300_000,
              cd: root,
              env: [{"LOOP_ON_WAIT_INPUT", file}],
              stderr_to_stdout: true
            )
          end)

        case result do
          {_, 0} ->
            event(root, "on_wait", %{"input" => input})
            :ok

          {out, status} ->
            event(root, "on_wait_failed", %{"status" => status, "output" => out, "input" => input})

            {:error, {status, out}}
        end
    end
  end

  @doc """
  The orchestrator's one push (`coding-loop/FR-2041`): with a question or a
  block, one `notify/3` call batching them with every open person-addressed
  item; with neither, nothing is sent and a `push_skipped` event is recorded.
  """
  @spec push(Path.t(), keyword() | nil, [String.t()], String.t() | nil) ::
          :sent | :skipped | {:error, term()}
  def push(root, config, questions, block) do
    if questions == [] and block in [nil, ""] do
      event(root, "push_skipped", %{"open_person" => length(person_items(root))})
      :skipped
    else
      input = %{
        "kind" => "push",
        "questions" => questions,
        "block" => block,
        "person" =>
          for(
            i <- person_items(root),
            do: %{"key" => i.key, "kind" => i.kind, "change" => i.change, "reason" => i.reason}
          )
      }

      with :ok <- notify(root, config, input), do: :sent
    end
  end

  defp person_items(root), do: Enum.filter(items(root), &(&1.addressee == "person"))

  defp event(root, kind, data),
    do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)
end
