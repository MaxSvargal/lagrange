defmodule Gatehouse.OpenSpec.Land do
  @moduledoc """
  One landing queue per repository and one lander at a time
  (`coding-loop/FR-155`). `enqueue/3` adds a lane's branch to the queue under
  the repository's common git directory (`Gatehouse.OpenSpec.Land.Store`), so
  every worktree and every orchestrator on the machine reads one queue; a
  queued branch keeps its place and gets its head updated. `run/2` takes the
  lander lock (`Gatehouse.OpenSpec.Land.Lock`), or returns `{:busy, ...}` at
  once when a live lander holds it, and lands the entries first in, first
  out by the steps of `Gatehouse.OpenSpec.Land.Steps` until the queue is
  empty, then releases the lock. A landed entry leaves the queue with its
  merge sha in the land log. An entry whose step fails is logged with the
  step and its finding and stays queued, skipped by every lander until its
  head changes, and the lander goes on with the entries behind it
  (`coding-loop/FR-10394`). Before the finish gate an entry passes
  `Gatehouse.Landing.checks/2` against the base (`coding-loop/FR-10391`).
  The loop runner queues its branch as the entry's owner and lands it itself
  when its turn comes, under the same lock (`run/2`'s `:own`).
  A branch the lander itself landed has its finished worktree pruned
  afterwards (`testing/FR-1340`), by the prune of `testing/FR-1060`; the
  lines it printed ride in the outcome's `"pruned"`. A branch landed for its
  owner is left to the owner, whose worktree it still reads.
  A landed outcome carries `queued`, when its branch was first queued, and
  `lead_s`, the seconds since (`coding-loop/FR-683`); `status/1` reports
  their median and p90. `command/3` is `mix gatehouse.land`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land.{Lock, Steps, Store}
  alias Gatehouse.Worktrees.Prune

  @attempts 3
  @last 10
  @lead_landings 20
  @log_window 500
  @poll_ms 1_000

  @doc """
  Queues `branch` (default the branch checked out at `root`). Options:
  `:change` (the change it lands), `:lane` (its worktree; default the
  worktree that has the branch checked out), `:owner` (true: this OS
  process lands the entry itself through `run/2`'s `:own`, and other landers
  leave it to it while it lives), `:priority` (`"urgent"` forms batches of
  its own ahead of the queue, `coding-loop/FR-1966`; default normal), `:fields` (more fields the entry carries,
  such as a hand-back record's `rehearse`, `approve` and `priority`),
  `:no_carry` (true: a superseding entry keeps only its own `approve` names,
  `coding-loop/FR-1573`), `:base` (the branch whose approved changes are not
  carried; default as `run/2`). A head whose last landing failed is landed
  again, logged `requeued`.
  """
  @spec enqueue(Path.t(), String.t() | nil, keyword()) :: {:ok, map()} | {:error, String.t()}
  def enqueue(root, branch \\ nil, opts \\ []) do
    with {:ok, branch} <- branch(root, branch),
         {:ok, head} <- Steps.git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> branch]),
         {:ok, lane} <- lane(root, branch, opts[:lane]) do
      entry = %{
        "branch" => branch,
        "change" => opts[:change],
        "head" => head,
        "lane" => lane,
        "queued" => now()
      }

      entry = if opts[:owner], do: Map.put(entry, "owner", owner()), else: entry
      entry = Map.merge(Map.new(opts[:fields] || %{}), entry)

      entry =
        if opts[:priority] == "urgent",
          do: Map.merge(entry, urgent_fields(opts)),
          else: entry

      dir = Store.dir(root)
      if {branch, head} in failed(dir), do: Store.log(dir, outcome(entry, "requeued", %{}))
      queued = Store.put(dir, entry)
      {:ok, supersede_ancestors(root, dir, queued, opts)}
    else
      {:error, message} when is_binary(message) -> {:error, message}
    end
  end

  defp urgent_fields(opts) do
    %{"priority" => "urgent", "grant" => opts[:grant], "reason" => opts[:reason]}
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
  end

  @doc """
  Queues the lane a hand-back record names (`coding-loop/FR-955`): the
  record at `path` is `Gatehouse.LaneReport`'s file. It refuses a record
  whose landing status is not `done`, naming the cause, and a record whose
  tip the remote does not hold for the lane's branch, naming both shas, read
  from the remote itself. Otherwise it queues the branch with the recorded
  `queue` options and supersedes the queued entries `supersedes` names.
  """
  @spec enqueue_from_handback(Path.t(), Path.t()) :: {:ok, map()} | {:error, String.t()}
  def enqueue_from_handback(root, path) do
    with {:ok, record} <- record(path),
         landing = record["landing"] || %{},
         :ok <- done(path, landing["status"]),
         {:ok, branch} <- record_branch(path, record),
         :ok <- pushed(root, path, branch, landing["tip"]) do
      queue = landing["queue"] || %{}

      fields =
        %{
          "rehearse" => queue["rehearse"],
          "approve" => queue["approve"],
          "priority" => queue["priority"],
          "repository" => queue["repository"],
          "handback" => path
        }
        |> Map.reject(fn {_key, value} -> value in [nil, []] end)

      with {:ok, entry} <- enqueue(root, branch, change: queue["change"], fields: fields) do
        supersede_named(root, entry, landing["supersedes"] || [], path)
        {:ok, entry}
      end
    end
  end

  defp record(path) do
    with {:ok, text} <- File.read(path),
         {:ok, %{} = record} <- JSON.decode(text) do
      {:ok, record}
    else
      {:error, reason} when is_atom(reason) ->
        {:error, "cannot read the hand-back record #{path}: #{:file.format_error(reason)}"}

      _ ->
        {:error, "#{path} is not a hand-back record (a JSON object)"}
    end
  end

  defp done(_path, %{"state" => "done"}), do: :ok

  defp done(path, %{"state" => "failed"} = status),
    do:
      {:error, "#{path}: the lane failed: #{status["cause"] || "no cause given"}; nothing queued"}

  defp done(path, _status),
    do:
      {:error,
       "#{path}: the lane recorded no landing status; nothing queued\n" <>
         "fix: mix gatehouse.lane.note status done"}

  defp record_branch(_path, %{"branch" => branch}) when is_binary(branch) and branch != "",
    do: {:ok, branch}

  defp record_branch(path, _record), do: {:error, "#{path} names no branch; nothing queued"}

  defp pushed(_root, path, _branch, nil),
    do:
      {:error,
       "#{path} records no pushed tip; nothing queued\nfix: push the lane with mix gatehouse.lane.push"}

  defp pushed(root, path, branch, %{"head" => head} = tip) do
    remote = tip["remote"] || "server"

    case Steps.git(root, ["ls-remote", remote, "refs/heads/" <> branch]) do
      {:ok, out} ->
        case out |> String.split() |> List.first() do
          ^head ->
            :ok

          held ->
            {:error,
             "#{path}: the record's tip #{head} is not what #{remote} holds for #{branch} " <>
               "(#{held || "no such branch"}); nothing queued"}
        end

      {:error, finding} ->
        {:error, "cannot read #{remote} for #{branch}: #{finding}; nothing queued"}
    end
  end

  defp supersede_named(root, new, names, path) do
    dir = Store.dir(root)

    for entry <- Store.entries(dir),
        entry["branch"] != new["branch"],
        entry["branch"] in names or Path.basename(entry["file"] || "") in names do
      supersede(dir, entry, "named by the hand-back record #{path}", %{
        "by" => new["branch"],
        "by_head" => new["head"],
        "record" => path
      })
    end

    :ok
  end

  # `coding-loop/FR-953`: an entry whose head the new head carries is redundant.
  # `coding-loop/FR-1573`: the new entry carries the approve names of the
  # entries it supersedes, less those the base already carries as approved.
  defp supersede_ancestors(root, dir, new, opts) do
    old =
      for entry <- Store.entries(dir),
          entry["branch"] != new["branch"],
          ancestor?(root, entry["head"], new["head"]),
          do: entry

    own = List.wrap(new["approve"])
    theirs = old |> Enum.flat_map(&List.wrap(&1["approve"])) |> Enum.uniq()
    {carried, approve} = carry(root, own, theirs, opts)
    key = if opts[:no_carry], do: "dropped", else: "carried"

    for entry <- old do
      names = Enum.filter(List.wrap(entry["approve"]), &(&1 in carried))
      fields = %{"by" => new["branch"], "by_head" => new["head"]}
      fields = if names == [], do: fields, else: Map.put(fields, key, names)
      supersede(dir, entry, "descendant", fields)
    end

    if approve == own, do: new, else: Store.replace(dir, Map.put(new, "approve", approve))
  end

  defp carry(_root, own, [], _opts), do: {[], own}

  defp carry(root, own, theirs, opts) do
    if opts[:no_carry] do
      {theirs -- own, own}
    else
      approved = approved_on_base(root, opts[:base], theirs)
      carried = Enum.reject(theirs, &(&1 in own or &1 in approved))
      {carried, own ++ carried}
    end
  end

  @approved ~w(approved in-progress verified)

  defp approved_on_base(root, base, names) do
    ref = "refs/heads/" <> base(root, base)

    archived =
      case Steps.git(root, ["ls-tree", "--name-only", ref <> ":openspec/changes/archive"]) do
        {:ok, out} -> String.split(out, "\n", trim: true)
        {:error, _} -> []
      end

    Enum.filter(names, fn name ->
      Enum.any?(archived, &String.ends_with?(&1, "-" <> name)) or
        case Steps.git(root, ["show", "#{ref}:openspec/changes/#{name}/.openspec.yaml"]) do
          {:ok, yaml} -> change_status(yaml) in @approved
          {:error, _} -> false
        end
    end)
  end

  # `coding-loop/FR-10395`: the branch's own ref, rebased in its lane, counts too, so an
  # entry swapped onto the base before a crash kept its outcome is not landed twice.
  defp drop_merged(ctx) do
    ref = "refs/heads/" <> ctx.base

    for entry <- Store.entries(ctx.dir),
        ancestor?(ctx.root, entry["head"], ref) or
          ancestor?(ctx.root, tip(ctx.root, entry["branch"]), ref) do
      supersede(ctx.dir, entry, "merged", %{"by" => ctx.base})
    end

    :ok
  end

  defp supersede(dir, entry, reason, fields) do
    Store.remove(dir, entry)

    entry
    |> outcome("superseded", Map.put(fields, "reason", reason))
    |> then(&Store.log(dir, &1))
  end

  defp change_status(yaml) do
    case Regex.run(~r/^status:\s*(\S+)/m, yaml, capture: :all_but_first) do
      [status] -> status
      nil -> nil
    end
  end

  defp tip(root, branch) do
    case Steps.git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> branch]) do
      {:ok, sha} -> sha
      {:error, _} -> nil
    end
  end

  defp ancestor?(_root, nil, _ref), do: false

  defp ancestor?(root, head, ref),
    do: match?({:ok, _}, Steps.git(root, ["merge-base", "--is-ancestor", head, ref]))

  defp owner do
    pid = System.pid()
    %{"pid" => pid, "started" => Lock.started(pid)}
  end

  defp branch(root, nil) do
    case Steps.git(root, ["symbolic-ref", "--short", "HEAD"]) do
      {:ok, branch} -> {:ok, branch}
      {:error, _} -> {:error, "#{root} is on no branch; name the branch to enqueue"}
    end
  end

  defp branch(_root, branch), do: {:ok, branch}

  defp lane(_root, _branch, lane) when is_binary(lane), do: {:ok, Path.expand(lane)}

  defp lane(root, branch, nil) do
    case Steps.checkout_of(root, branch) do
      nil -> {:error, "no worktree has #{branch} checked out; give --lane PATH"}
      path -> {:ok, path}
    end
  end

  @doc "The queue of the repository holding `root`, first in first."
  @spec queue(Path.t()) :: [map()]
  def queue(root), do: root |> Store.dir() |> Store.entries()

  @doc "Takes `branch`'s entry out of the queue of the repository holding `root`."
  @spec dequeue(Path.t(), String.t()) :: :ok
  def dequeue(root, branch) do
    dir = Store.dir(root)
    for entry <- Store.entries(dir), entry["branch"] == branch, do: Store.remove(dir, entry)
    :ok
  end

  @doc """
  Holds `branch`'s entry (`coding-loop/FR-954`): the lander skips it. `cause`
  is `{:branch, name}`, `{:commit, sha}`, `{:change, name}`, whose landing
  lifts the hold, or `{:text, text}`, which only `unhold/2` lifts.
  """
  @spec hold(Path.t(), String.t(), {:branch | :commit | :change | :text, String.t()}) ::
          {:ok, map()} | {:error, String.t()}
  def hold(root, branch, {kind, value}) when kind in [:branch, :commit, :change, :text] do
    dir = Store.dir(root)

    case Enum.find(Store.entries(dir), &(&1["branch"] == branch)) do
      nil ->
        {:error, "#{branch} is not queued"}

      entry ->
        cause = %{to_string(kind) => value}
        cause = Map.merge(cause, pinned(root, kind, value))
        {:ok, Store.replace(dir, Map.put(entry, "held", cause))}
    end
  end

  defp pinned(root, :branch, name) do
    case Steps.git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> name]) do
      {:ok, sha} -> %{"sha" => sha}
      {:error, _} -> %{}
    end
  end

  defp pinned(_root, _kind, _value), do: %{}

  @doc "Lifts the hold of `branch`'s entry by hand; it keeps its place."
  @spec unhold(Path.t(), String.t()) :: :ok
  def unhold(root, branch) do
    dir = Store.dir(root)

    for entry <- Store.entries(dir), entry["branch"] == branch do
      Store.replace(dir, Map.delete(entry, "held"))
    end

    :ok
  end

  # `coding-loop/FR-954`: after a landing, a hold whose ref cause main now
  # contains is lifted; the entry keeps its file, so its place and its time.
  defp landed([%{"outcome" => "landed"} = outcome | _]), do: outcome
  defp landed(_done), do: nil

  defp lift_holds(ctx, landing) do
    for %{"held" => cause} = entry <- Store.entries(ctx.dir),
        cause_landed?(ctx, cause, landing) do
      Store.replace(ctx.dir, Map.delete(entry, "held"))

      fields = %{"queued" => entry["queued"], "cause" => cause}

      fields =
        if landing,
          do: Map.merge(fields, %{"landing" => landing["branch"], "merge" => landing["merge"]}),
          else: fields

      Store.log(ctx.dir, outcome(entry, "unheld", fields))
    end

    :ok
  end

  defp cause_landed?(ctx, %{"branch" => name} = cause, landing) do
    base = "refs/heads/" <> ctx.base

    (landing && landing["branch"] == name) ||
      ancestor?(ctx.root, cause["sha"], base) ||
      case Steps.git(ctx.root, ["rev-parse", "--verify", "-q", "refs/heads/" <> name]) do
        {:ok, sha} -> ancestor?(ctx.root, sha, base)
        {:error, _} -> false
      end
  end

  defp cause_landed?(ctx, %{"commit" => sha}, _landing),
    do: ancestor?(ctx.root, sha, "refs/heads/" <> ctx.base)

  defp cause_landed?(ctx, %{"change" => change}, landing) do
    (landing && landing["change"] == change) ||
      case Steps.git(ctx.root, [
             "ls-tree",
             "--name-only",
             "refs/heads/#{ctx.base}:openspec/changes/archive"
           ]) do
        {:ok, names} ->
          names |> String.split("\n") |> Enum.any?(&String.ends_with?(&1, "-" <> change))

        {:error, _} ->
          false
      end
  end

  defp cause_landed?(_ctx, _text, _landing), do: false

  @doc """
  Lands the queue of the repository holding `root`. Options: `:steps`, the
  step runner (default `Gatehouse.OpenSpec.Land.Steps.run_step/3`);
  `:prune`, the prune function (default `Gatehouse.Worktrees.Prune.run/2`);
  `:base`, the base branch (default the local branch `Gatehouse.Base.ref/1`
  names); `:own`, a map from a branch to `fn entry -> result end` that
  lands that entry itself under the lock, for the loop runner, whose
  `{:ok, merge}` or `{:error, kind, detail}` is the outcome's `:result`;
  `:wait`, true to wait for a live lander instead of returning `{:busy,
  ...}`. An entry its live owner queued (`enqueue/3`'s `:owner`) and this
  run does not own ends the run, for its owner to land; one whose owner is
  gone leaves the queue as failed. `{:ok, outcomes}` when the queue
  emptied, `{:error, outcomes}` when an entry failed, `{:waiting, outcomes}`
  when the first entry's proof found no seat to run it and stays queued
  (`coding-loop/FR-682`; `mix gatehouse.land run` exits 75), `{:busy, %{pid: pid,
  queued: count}}` when a live lander holds the lock.
  """
  @spec run(Path.t(), keyword()) ::
          {:ok, [map()]}
          | {:error, [map()]}
          | {:waiting, [map()]}
          | {:busy, %{pid: String.t(), queued: non_neg_integer()}}
  def run(root, opts \\ []) do
    dir = Store.dir(root)

    case Lock.take(dir) do
      {:busy, lock} ->
        if opts[:wait] do
          Process.sleep(opts[:poll_ms] || @poll_ms)
          run(root, opts)
        else
          {:busy, %{pid: lock["pid"], queued: length(Store.entries(dir))}}
        end

      {:ok, me} ->
        ctx = %{
          root: root,
          dir: dir,
          base: base(root, opts[:base]),
          runner: opts[:steps] || (&Steps.run_step/3),
          prune: opts[:prune] || (&Prune.run/2),
          own: opts[:own] || %{}
        }

        try do
          drain(ctx, me, [])
        after
          Lock.release(dir, me)
        end
    end
  end

  defp drain(ctx, me, done) do
    drop_merged(ctx)
    lift_holds(ctx, landed(done))

    failed = failed(ctx.dir)

    case Enum.reject(
           Store.entries(ctx.dir),
           &(&1["held"] || {&1["branch"], &1["head"]} in failed)
         ) do
      [] ->
        if Enum.any?(done, &(&1["outcome"] == "failed" and not Map.has_key?(&1, :result))),
          do: {:error, Enum.reverse(done)},
          else: {:ok, Enum.reverse(done)}

      [entry | _] ->
        me = Lock.heartbeat(ctx.dir, me, %{"branch" => entry["branch"], "step" => "start"})
        beat = fn step -> Lock.heartbeat(ctx.dir, me, %{"step" => to_string(step)}) end
        fun = Map.get(ctx.own, entry["branch"])
        owner = entry["owner"]

        cond do
          fun ->
            outcome = owned(entry, fun.(entry))
            settle(ctx, me, entry, outcome, done)

          owner != nil and Lock.live?(owner) ->
            {:ok, Enum.reverse(done)}

          owner != nil ->
            gone = %{"step" => "owner", "finding" => "the process that queued it is gone"}
            settle(ctx, me, entry, outcome(entry, "failed", gone), done)

          true ->
            outcome = ctx |> land(entry, beat, @attempts) |> prune_landed(ctx)
            Store.log(ctx.dir, outcome)

            case outcome do
              %{"outcome" => "landed"} ->
                Store.remove(ctx.dir, entry)
                drain(ctx, me, [outcome | done])

              %{"outcome" => "waiting"} ->
                {:waiting, Enum.reverse([outcome | done])}

              _failed ->
                drain(ctx, me, [outcome | done])
            end
        end
    end
  end

  # `coding-loop/FR-10394`: an entry whose head failed stays queued for its owner or the
  # train to settle, and no lander lands it again or stops behind it.
  defp failed(dir) do
    dir
    |> Store.outcomes(@log_window)
    |> Enum.group_by(&{&1["branch"], &1["head"]})
    |> Enum.flat_map(fn {key, rows} ->
      if List.last(rows)["outcome"] == "failed", do: [key], else: []
    end)
    |> MapSet.new()
  end

  # ⚠️ An owned entry leaves the queue whatever its outcome: its owner holds the result and
  # queues it again to retry.
  defp settle(ctx, me, entry, outcome, done) do
    Store.log(ctx.dir, Map.delete(outcome, :result))
    Store.remove(ctx.dir, entry)
    drain(ctx, me, [outcome | done])
  end

  # A landing's housekeeping never changes its result (`testing/FR-1340`).
  defp prune_landed(%{"outcome" => "landed", "branch" => branch} = outcome, ctx) do
    {:ok, lines} = Agent.start_link(fn -> [] end)
    report = fn line -> Agent.update(lines, &[line | &1]) end

    try do
      %{freed: freed} = ctx.prune.(ctx.root, only: [branch], report: report)
      report.("freed #{Gatehouse.Disk.size(freed)}")
    rescue
      error -> report.("prune failed: " <> Exception.message(error))
    end

    pruned = lines |> Agent.get(& &1) |> Enum.reverse()
    Agent.stop(lines)
    Map.put(outcome, "pruned", pruned)
  end

  defp prune_landed(outcome, _ctx), do: outcome

  defp owned(entry, {:ok, merge} = result),
    do: entry |> outcome("landed", %{"merge" => merge}) |> Map.put(:result, result)

  defp owned(entry, {:error, kind, detail} = result) do
    finding = %{"step" => to_string(kind), "finding" => inspect(detail, limit: 20)}
    entry |> outcome("failed", finding) |> Map.put(:result, result)
  end

  defp land(_ctx, entry, _beat, 0),
    do: outcome(entry, "failed", %{"step" => "swap", "finding" => "the base kept moving"})

  defp land(%{root: root, base: base} = ctx, entry, beat, left) do
    lane = entry["lane"]
    branch = entry["branch"]
    subject = "Land " <> (entry["change"] || branch)

    with :ok <- Steps.ready(lane, branch),
         {:ok, old} <- Steps.git(root, ["rev-parse", "refs/heads/" <> base]),
         _ = beat.(:rebase),
         :ok <- Steps.rebase(lane, old),
         :ok <- Steps.messages(lane, old),
         :ok <- Steps.format(lane),
         _ = beat.(:static),
         :ok <- Steps.landing(lane, old),
         :ok <- Steps.gate(entry, lane, ctx.runner, beat),
         _ = beat.(:merge),
         {:ok, merge} <- Steps.merge(lane, branch, old, subject),
         :ok <- Steps.swap(root, base, merge, old),
         _ = beat.(:note),
         :ok <- Steps.note(root, ctx.dir, entry, merge) do
      outcome(entry, "landed", %{"merge" => merge})
    else
      :moved ->
        land(ctx, entry, beat, left - 1)

      {:error, step, finding} ->
        outcome(entry, "failed", %{"step" => step, "finding" => finding})

      {:wait, step, finding} ->
        outcome(entry, "waiting", %{"step" => step, "finding" => finding})

      {:error, finding} ->
        outcome(entry, "failed", %{"step" => "base", "finding" => finding})
    end
  end

  defp outcome(entry, kind, fields) do
    time = now()

    entry
    |> Map.take(["branch", "change", "lane"])
    |> Map.merge(%{"outcome" => kind, "head" => entry["head"], "time" => time})
    |> Map.merge(lead(kind, entry["queued"], time))
    |> Map.merge(fields)
  end

  # `coding-loop/FR-683`: a landing carries the time its branch was first
  # queued and the whole seconds since.
  defp lead("landed", queued, time) when is_binary(queued) do
    with {:ok, from, _} <- DateTime.from_iso8601(queued),
         {:ok, to, _} <- DateTime.from_iso8601(time) do
      %{"queued" => queued, "lead_s" => DateTime.diff(to, from)}
    else
      _ -> %{}
    end
  end

  defp lead(_kind, _queued, _time), do: %{}

  defp base(_root, base) when is_binary(base), do: base

  defp base(root, nil) do
    ref = Gatehouse.Base.ref(root)

    case Steps.git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> ref]) do
      {:ok, _} -> ref
      {:error, _} -> ref |> String.split("/", parts: 2) |> List.last()
    end
  end

  @doc """
  The lander, the queue in order, the last ten outcomes and the lead time
  (`coding-loop/FR-683`: the median and p90 seconds over the last 20
  landings that carry one, nil before the first) of the repository holding
  `root`.
  """
  @spec status(Path.t()) :: %{
          lander: map() | nil,
          queue: [map()],
          outcomes: [map()],
          lead: %{median_s: integer(), p90_s: integer(), count: pos_integer()} | nil
        }
  def status(root) do
    dir = Store.dir(root)
    lock = Lock.read(dir)

    %{
      lander: if(Lock.live?(lock), do: lock),
      queue: Store.entries(dir),
      outcomes: Store.outcomes(dir, @last),
      lead: lead(dir)
    }
  end

  @doc """
  `coding-loop/FR-650`: the queue of the repository holding `root` is
  overdue when its oldest entry has waited `hours` or more at `now`. Returns
  that entry, its whole hours of wait and what holds the queue (`{:lander,
  pid}`, `{:owner, pid}` for the entry's live owner, or `:nothing`), or nil
  when it is not overdue or `hours` is nil (no `land: [cadence_hours:]`).
  """
  @spec overdue(Path.t(), pos_integer() | nil, DateTime.t()) ::
          %{entry: map(), wait_h: non_neg_integer(), holder: {atom(), String.t()} | :nothing}
          | nil
  def overdue(_root, nil, _now), do: nil

  def overdue(root, hours, now) do
    dir = Store.dir(root)

    dated =
      for entry <- Store.entries(dir),
          {:ok, at, _} <- [DateTime.from_iso8601(entry["queued"] || "")],
          do: {entry, at}

    with [_ | _] <- dated,
         {entry, at} = Enum.min_by(dated, fn {_e, at} -> at end, DateTime),
         wait = DateTime.diff(now, at),
         true <- wait >= hours * 3600 do
      %{entry: entry, wait_h: div(wait, 3600), holder: holder(dir, entry)}
    else
      _ -> nil
    end
  end

  defp holder(dir, entry) do
    lock = Lock.read(dir)

    cond do
      Lock.live?(lock) -> {:lander, lock["pid"]}
      Lock.live?(entry["owner"]) -> {:owner, entry["owner"]["pid"]}
      true -> :nothing
    end
  end

  defp lead(dir) do
    leads =
      for %{"outcome" => "landed", "lead_s" => s} when is_integer(s) <-
            Store.outcomes(dir, @log_window),
          do: s

    case leads |> Enum.take(-@lead_landings) |> Enum.sort() do
      [] ->
        nil

      sorted ->
        count = length(sorted)

        %{
          median_s: Enum.at(sorted, div(count - 1, 2)),
          p90_s: Enum.at(sorted, ceil(0.9 * count) - 1),
          count: count
        }
    end
  end

  @doc """
  `mix gatehouse.land` at checkout `root`: `enqueue [BRANCH] [--change
  CHANGE] [--lane PATH] [--no-carry] [--urgent --grant ID --reason TEXT]`,
  `enqueue --from-handback PATH`, `run` or `status`. `--urgent` (`coding-loop/FR-1966`) needs a grant that
  `land: [hotfix_grants:]` holds for `hotfix` and a reason, and is refused
  to an agent (`opts[:actor]`, default `GATEHOUSE_ACTOR`). `opts` go to
  `run/2`. Returns the exit status and the text to print.
  """
  @spec command(Path.t(), [String.t()], keyword()) :: {non_neg_integer(), String.t()}
  def command(root, argv, opts) do
    {flags, args, _} =
      OptionParser.parse(argv,
        strict: [
          change: :string,
          lane: :string,
          urgent: :boolean,
          grant: :string,
          reason: :string,
          from_handback: :string,
          no_carry: :boolean
        ]
      )

    from_handback = flags[:from_handback]

    case args do
      ["enqueue"] when is_binary(from_handback) ->
        case enqueue_from_handback(root, Path.expand(from_handback)) do
          {:ok, entry} ->
            {0,
             "queued #{entry["branch"]} at #{short(entry["head"])} from its hand-back record (#{length(queue(root))} queued)"}

          {:error, message} ->
            {1, "gatehouse.land enqueue: " <> message}
        end

      ["enqueue" | rest] when length(rest) <= 1 ->
        with {:ok, priority} <-
               priority(root, flags, opts[:actor] || Gatehouse.Config.env("GATEHOUSE_ACTOR")),
             {:ok, entry} <-
               enqueue(
                 root,
                 List.first(rest),
                 Keyword.take(flags, [:change, :lane, :no_carry]) ++ priority
               ) do
          {0,
           "queued #{entry["branch"]} at #{short(entry["head"])}#{urgent_note(entry)} (#{length(queue(root))} queued)"}
        else
          {:error, message} ->
            {1, "gatehouse.land enqueue: " <> message}
        end

      ["run"] ->
        case run(root, opts) do
          {:busy, %{pid: pid, queued: count}} ->
            {0, "a lander runs: pid #{pid}, #{count} queued"}

          {:ok, outcomes} ->
            {0,
             Enum.map_join(outcomes, "\n", &describe/1) |> default("queue empty; nothing to land")}

          {:error, outcomes} ->
            {1, Enum.map_join(outcomes, "\n", &describe/1)}

          {:waiting, outcomes} ->
            {75, Enum.map_join(outcomes, "\n", &describe/1)}
        end

      ["status"] ->
        hours = Keyword.get(Gatehouse.Config.section(:land, root), :cadence_hours)
        {0, render(status(root), overdue(root, hours, clock()))}

      _ ->
        {2,
         "usage: mix gatehouse.land enqueue [BRANCH] [--change CHANGE] [--lane PATH] [--no-carry] [--urgent --grant ID --reason TEXT] | enqueue --from-handback PATH | run | status"}
    end
  end

  # `coding-loop/FR-1966`: an urgent entry needs a hotfix grant and a reason,
  # and never comes from an agent; until the grants table of
  # `coding-loop/FR-904` is built the grants are `land: [hotfix_grants:]`.
  defp priority(root, flags, actor) do
    grant = flags[:grant]
    grants = :land |> Gatehouse.Config.section(root) |> hotfix_grants()

    cond do
      not Keyword.get(flags, :urgent, false) ->
        {:ok, []}

      actor == "agent" ->
        {:error, "--urgent: an agent session never queues an urgent entry"}

      grant in [nil, ""] ->
        {:error, "--urgent needs --grant ID, a grant held for hotfix"}

      grant not in grants ->
        {:error,
         "--urgent: grant #{grant} is not held for hotfix (land: [hotfix_grants:] holds #{inspect(grants)})"}

      flags[:reason] in [nil, ""] ->
        {:error, "--urgent needs --reason TEXT"}

      true ->
        {:ok, [priority: "urgent", grant: grant, reason: flags[:reason]]}
    end
  end

  defp hotfix_grants(land), do: land |> Keyword.get(:hotfix_grants, []) |> Enum.map(&to_string/1)

  defp urgent_note(%{"priority" => "urgent", "grant" => grant}), do: " urgent by grant #{grant}"
  defp urgent_note(_entry), do: ""

  defp render(%{lander: lander, queue: queue, outcomes: outcomes, lead: lead}, overdue) do
    lander_line =
      case lander do
        nil ->
          "lander: none"

        lock ->
          "lander: pid #{lock["pid"]} since #{lock["since"]}, #{lock["step"]} #{lock["branch"]} (heartbeat #{lock["heartbeat"]})"
      end

    queue_lines =
      queue
      |> Enum.with_index(1)
      |> Enum.map(fn {e, i} ->
        "  #{i}. #{e["branch"]} #{short(e["head"])} change #{e["change"] || "-"} lane #{e["lane"]} queued #{e["queued"]}#{held_note(e)}"
      end)

    Enum.join(
      [lander_line, lead_line(lead)] ++
        overdue_line(overdue) ++
        ["queue (#{length(queue)}):" | queue_lines] ++
        ["last outcomes:" | Enum.map(outcomes, &("  " <> describe(&1)))],
      "\n"
    )
  end

  defp overdue_line(nil), do: []

  defp overdue_line(%{entry: entry, wait_h: hours, holder: holder}),
    do: ["overdue: #{entry["branch"]} waited #{hours}h, #{holder_text(holder)}"]

  defp holder_text(:nothing), do: "nothing holds it"
  defp holder_text({:lander, pid}), do: "held by the lander pid #{pid}"
  defp holder_text({:owner, pid}), do: "held by its owner pid #{pid}"

  defp held_note(%{"held" => cause}), do: " HELD by " <> (cause |> Map.drop(["sha"]) |> inspect())
  defp held_note(_entry), do: ""

  defp describe(%{"outcome" => "landed"} = o) do
    pruned = Enum.map(o["pruned"] || [], &("  " <> &1))
    Enum.join(["#{o["time"]} landed #{o["branch"]} as #{short(o["merge"])}" | pruned], "\n")
  end

  defp describe(%{"outcome" => "waiting"} = o),
    do: "#{o["time"]} waiting #{o["branch"]} at #{o["step"]}: #{o["finding"]}"

  defp describe(%{"outcome" => "unheld"} = o),
    do: "#{o["time"]} unheld #{o["branch"]} after #{o["landing"] || "main"}"

  defp describe(%{"outcome" => "flight_kept"} = o),
    do:
      "#{o["time"]} flight_kept #{o["branch"]}: base #{short(o["old_base"])} -> #{short(o["new_base"])}"

  defp describe(%{"outcome" => "superseded"} = o),
    do:
      "#{o["time"]} superseded #{o["branch"]} (#{o["reason"]}) by #{o["by"]}" <>
        names(" carried", o["carried"]) <> names(" dropped", o["dropped"])

  defp describe(o), do: "#{o["time"]} failed #{o["branch"]} at #{o["step"]}: #{o["finding"]}"

  defp names(_label, names) when names in [nil, []], do: ""
  defp names(label, names), do: label <> " " <> Enum.join(names, " ")

  defp lead_line(nil), do: "lead: none yet"

  defp lead_line(%{median_s: median, p90_s: p90, count: count}),
    do: "lead: median #{minutes(median)} min, p90 #{minutes(p90)} min over #{count} landings"

  defp minutes(seconds), do: div(seconds + 30, 60)

  defp default("", text), do: text
  defp default(text, _), do: text

  defp short(nil), do: "-"
  defp short(sha), do: String.slice(sha, 0, 9)

  defp now, do: clock() |> DateTime.to_iso8601()

  defp clock do
    clock = Gatehouse.Config.override(:land_now) || (&DateTime.utc_now/0)
    DateTime.truncate(clock.(), :second)
  end
end
