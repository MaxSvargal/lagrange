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
  step and its finding, and the lander stops there, the entry still queued.
  `command/3` is `mix gatehouse.land`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Land.{Lock, Steps, Store}

  @attempts 3
  @last 10

  @doc """
  Queues `branch` (default the branch checked out at `root`). Options:
  `:change` (the change it lands), `:lane` (its worktree; default the
  worktree that has the branch checked out).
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

      {:ok, Store.put(Store.dir(root), entry)}
    else
      {:error, message} when is_binary(message) -> {:error, message}
    end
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

  @doc """
  Lands the queue of the repository holding `root`. Options: `:steps`, the
  step runner (default `Gatehouse.OpenSpec.Land.Steps.run_step/3`), and
  `:base`, the base branch (default the local branch `Gatehouse.Base.ref/1`
  names). `{:ok, outcomes}` when the queue emptied, `{:error, outcomes}`
  when an entry failed, `{:busy, %{pid: pid, queued: count}}` when a live
  lander holds the lock.
  """
  @spec run(Path.t(), keyword()) ::
          {:ok, [map()]}
          | {:error, [map()]}
          | {:busy, %{pid: String.t(), queued: non_neg_integer()}}
  def run(root, opts \\ []) do
    dir = Store.dir(root)

    case Lock.take(dir) do
      {:busy, lock} ->
        {:busy, %{pid: lock["pid"], queued: length(Store.entries(dir))}}

      {:ok, me} ->
        try do
          drain(root, dir, me, base(root, opts[:base]), opts[:steps] || (&Steps.run_step/3), [])
        after
          Lock.release(dir, me)
        end
    end
  end

  defp drain(root, dir, me, base, runner, done) do
    case Store.entries(dir) do
      [] ->
        {:ok, Enum.reverse(done)}

      [entry | _] ->
        me = Lock.heartbeat(dir, me, %{"branch" => entry["branch"], "step" => "start"})
        beat = fn step -> Lock.heartbeat(dir, me, %{"step" => to_string(step)}) end
        outcome = land(root, dir, entry, base, runner, beat, @attempts)
        Store.log(dir, outcome)

        case outcome do
          %{"outcome" => "landed"} ->
            Store.remove(dir, entry)
            drain(root, dir, me, base, runner, [outcome | done])

          _failed ->
            {:error, Enum.reverse([outcome | done])}
        end
    end
  end

  defp land(_root, _dir, entry, base, _runner, _beat, 0),
    do: outcome(entry, "failed", %{"step" => "swap", "finding" => "the base #{base} kept moving"})

  defp land(root, dir, entry, base, runner, beat, left) do
    lane = entry["lane"]
    branch = entry["branch"]
    subject = "Land " <> (entry["change"] || branch)

    with :ok <- Steps.ready(lane, branch),
         {:ok, old} <- Steps.git(root, ["rev-parse", "refs/heads/" <> base]),
         _ = beat.(:rebase),
         :ok <- Steps.rebase(lane, old),
         :ok <- Steps.gate(entry, lane, runner, beat),
         _ = beat.(:merge),
         {:ok, merge} <- Steps.merge(lane, branch, old, subject),
         :ok <- Steps.swap(root, base, merge, old),
         _ = beat.(:note),
         :ok <- Steps.note(root, dir, entry, merge) do
      outcome(entry, "landed", %{"merge" => merge})
    else
      :moved ->
        land(root, dir, entry, base, runner, beat, left - 1)

      {:error, step, finding} ->
        outcome(entry, "failed", %{"step" => step, "finding" => finding})

      {:error, finding} ->
        outcome(entry, "failed", %{"step" => "base", "finding" => finding})
    end
  end

  defp outcome(entry, kind, fields) do
    entry
    |> Map.take(["branch", "change", "lane"])
    |> Map.merge(%{"outcome" => kind, "head" => entry["head"], "time" => now()})
    |> Map.merge(fields)
  end

  defp base(_root, base) when is_binary(base), do: base

  defp base(root, nil) do
    ref = Gatehouse.Base.ref(root)

    case Steps.git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> ref]) do
      {:ok, _} -> ref
      {:error, _} -> ref |> String.split("/", parts: 2) |> List.last()
    end
  end

  @doc """
  The lander, the queue in order and the last ten outcomes of the
  repository holding `root`.
  """
  @spec status(Path.t()) :: %{lander: map() | nil, queue: [map()], outcomes: [map()]}
  def status(root) do
    dir = Store.dir(root)
    lock = Lock.read(dir)

    %{
      lander: if(Lock.live?(lock), do: lock),
      queue: Store.entries(dir),
      outcomes: Store.outcomes(dir, @last)
    }
  end

  @doc """
  `mix gatehouse.land` at checkout `root`: `enqueue [BRANCH] [--change
  CHANGE] [--lane PATH]`, `run` or `status`. `opts` go to `run/2`. Returns
  the exit status and the text to print.
  """
  @spec command(Path.t(), [String.t()], keyword()) :: {non_neg_integer(), String.t()}
  def command(root, argv, opts) do
    {flags, args, _} = OptionParser.parse(argv, strict: [change: :string, lane: :string])

    case args do
      ["enqueue" | rest] when length(rest) <= 1 ->
        case enqueue(root, List.first(rest), flags) do
          {:ok, entry} ->
            {0,
             "queued #{entry["branch"]} at #{short(entry["head"])} (#{length(queue(root))} queued)"}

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
        end

      ["status"] ->
        {0, render(status(root))}

      _ ->
        {2,
         "usage: mix gatehouse.land enqueue [BRANCH] [--change CHANGE] [--lane PATH] | run | status"}
    end
  end

  defp render(%{lander: lander, queue: queue, outcomes: outcomes}) do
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
        "  #{i}. #{e["branch"]} #{short(e["head"])} change #{e["change"] || "-"} lane #{e["lane"]} queued #{e["queued"]}"
      end)

    Enum.join(
      [lander_line, "queue (#{length(queue)}):" | queue_lines] ++
        ["last outcomes:" | Enum.map(outcomes, &("  " <> describe(&1)))],
      "\n"
    )
  end

  defp describe(%{"outcome" => "landed"} = o),
    do: "#{o["time"]} landed #{o["branch"]} as #{short(o["merge"])}"

  defp describe(o), do: "#{o["time"]} failed #{o["branch"]} at #{o["step"]}: #{o["finding"]}"

  defp default("", text), do: text
  defp default(text, _), do: text

  defp short(nil), do: "-"
  defp short(sha), do: String.slice(sha, 0, 9)

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
