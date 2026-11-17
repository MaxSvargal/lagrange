defmodule Gatehouse.HeavyRun.Queue do
  @moduledoc """
  Heavy runs queued first come, first served (`testing/FR-1239` to
  `testing/FR-1241`). A run is a ticket, `ID.json` in the queue directory
  beside the seat records (`Gatehouse.HeavyRun.Queue.Tickets`), and a runner
  started at enqueue (`Gatehouse.HeavyRun.Queue.Runner`): it waits until its
  ticket is the oldest admissible one and a seat is free, takes the seat as
  `Gatehouse.HeavyRun` does, runs the command with its timeout counted from
  then, and writes the exit code into the ticket, all under the queue lock. A
  ticket is `queued`, `running`, `ended`, `lost` or `superseded`, by a run of
  a descendant sha on its branch (`deployment/FR-386`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{DockerDisk, Records}
  alias Gatehouse.HeavyRun.Queue.{Runner, Tickets}

  @poll_ms 1_000
  @launch_grace_s 30
  @keep_s 7 * 24 * 3600
  @lost_exit 75
  @timeout_exit 124
  @superseded_exit 130
  @term_exit 143
  @kill_exit 137
  @tail_lines 40
  @final ["ended", "lost", "superseded"]

  @doc "This machine's queue directory, one per first seat port."
  @spec dir() :: Path.t()
  def dir, do: Path.join(Records.state_dir(), "gatehouse/queue-#{HeavyRun.port()}")

  @doc """
  Records a run and starts its runner, returning its id at once. `after:` an
  id of a run that must end first; `timeout_ms:` the run's time from its
  admission; `root:` the checkout its wait event and disk floor are read in;
  `branch:` and `sha:` the commit, superseding the queued runs of an ancestor
  sha of that branch but `main`, read in the repository `repo:` (or the cwd).
  With `supersede: true` each queued or running run of the same command and the same `root:` or `branch:`
  but `main` is cancelled first (`testing/FR-1325`).
  """
  @spec enqueue([String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def enqueue(command, opts \\ [])

  def enqueue([executable | _] = command, opts) do
    queue = dir()

    case System.find_executable(executable) do
      nil ->
        {:error, "no executable named #{executable}"}

      path ->
        {result, stops} =
          Tickets.locked(queue, fn ->
            if opts[:after] && !Tickets.read(queue, opts[:after]) do
              {{:error, "no run with id #{opts[:after]}"}, []}
            else
              supersede(queue, opts[:branch], opts[:sha], opts[:repo] || File.cwd!())
              id = new_id()
              stops = if opts[:supersede], do: supersede_key(queue, command, opts, id), else: []
              {{:ok, record(queue, id, command, path, opts)}, stops}
            end
          end)

        # A running run is stopped outside the lock: its runner ends the ticket under it.
        for ticket <- stops, do: stop_running(queue, ticket, [])
        result
    end
  end

  def enqueue([], _opts), do: {:error, "no command to run"}

  # Under the queue lock: each queued run of `branch` at an ancestor of `sha` ends `superseded`, its log
  # naming the newer sha; its runner finds the ticket no longer queued and leaves.
  defp supersede(_queue, branch, sha, _repo) when branch in [nil, "main"] or sha == nil, do: :ok

  defp supersede(queue, branch, sha, repo) do
    for %{"state" => "queued", "branch" => ^branch, "sha" => older} = ticket <- Tickets.all(queue),
        is_binary(older) and older != sha,
        ancestor?(repo, older, sha) do
      note = "superseded by #{String.slice(sha, 0, 8)}\n"
      File.write!(Tickets.log_path(queue, ticket["id"]), note, [:append])

      :ok =
        Tickets.write(
          queue,
          Map.merge(ticket, %{
            "state" => "superseded",
            "superseded_by" => sha,
            "ended" => System.os_time(:microsecond)
          })
        )
    end

    :ok
  end

  defp ancestor?(repo, older, newer) do
    {_, status} =
      System.cmd("git", ["-C", repo, "merge-base", "--is-ancestor", older, newer],
        stderr_to_stdout: true
      )

    status == 0
  end

  defp new_id,
    do:
      "#{System.os_time(:microsecond)}-#{Base.encode16(:crypto.strong_rand_bytes(2), case: :lower)}"

  # Under the queue lock (`testing/FR-1325`): each queued or running run of the same command that is not on `main`
  # and shares the new run's worktree root or its branch is cancelled with a note naming `new_id`. Returns the
  # running ones, which the caller stops once the lock is free.
  defp supersede_key(queue, command, opts, new_id) do
    for %{"state" => state} = ticket <- Tickets.all(queue),
        state in ["queued", "running"],
        ticket["command"] == command,
        ticket["branch"] != "main",
        same_key?(ticket, opts),
        {:stop, running} <- [cancel_locked(queue, ticket["id"], "superseded by #{new_id}")],
        do: running
  end

  defp same_key?(ticket, opts) do
    (opts[:root] != nil and ticket["root"] == opts[:root]) or
      (opts[:branch] not in [nil, "main"] and ticket["branch"] == opts[:branch])
  end

  defp record(queue, id, command, path, opts) do
    now = System.os_time(:microsecond)

    ticket = %{
      "id" => id,
      "command" => command,
      "path" => path,
      "cwd" => File.cwd!(),
      "root" => opts[:root],
      "env" => Runner.env_names(),
      "after" => opts[:after],
      "branch" => opts[:branch],
      "sha" => opts[:sha],
      "timeout_ms" => opts[:timeout_ms],
      "enqueued" => now,
      "state" => "queued"
    }

    Runner.launch(queue, ticket)
    id
  end

  @doc """
  Ends run `id` (`deployment/FR-393`, `testing/FR-1324`). A queued run's ticket becomes `ended` with exit 130 and
  `note:` in its log under the queue lock, so `wait` returns 130 and its runner finds the ticket no longer queued
  and leaves. A running run is marked `cancelling`, its command and every process under it stopped (TERM, then KILL
  after the grace) and its seat freed as its runner ends the ticket with exit 130; a run that ends by itself as the
  cancel arrives keeps its own exit code. `before_signal:` is a function called between the mark and the stop.
  An `ended` or `lost` run is refused and left as it is.
  """
  @spec cancel(String.t(), keyword()) :: :ok | {:error, String.t()}
  def cancel(id, opts \\ []) do
    queue = dir()

    case Tickets.locked(queue, fn -> cancel_locked(queue, id, opts[:note]) end) do
      {:stop, ticket} -> stop_running(queue, ticket, opts)
      result -> result
    end
  end

  defp cancel_locked(queue, id, note) do
    case Tickets.read(queue, id) do
      nil ->
        {:error, "no run with id #{id}"}

      %{"state" => "queued"} = ticket ->
        log_note(queue, id, note)

        Tickets.write(
          queue,
          Map.merge(ticket, %{
            "state" => "ended",
            "exit" => @superseded_exit,
            "ended" => System.os_time(:microsecond)
          })
        )

      %{"state" => "running"} = ticket ->
        log_note(queue, id, note)
        ticket = Map.put(ticket, "cancelling", true)
        :ok = Tickets.write(queue, ticket)
        {:stop, ticket}

      %{"state" => state} ->
        {:error, "run #{id} is #{state}, only a queued or running run can be cancelled"}
    end
  end

  defp log_note(_queue, _id, nil), do: :ok

  defp log_note(queue, id, note),
    do: File.write!(Tickets.log_path(queue, id), note <> "\n", [:append])

  defp stop_running(queue, %{"id" => id}, opts) do
    if hook = opts[:before_signal], do: hook.()

    case command_pid(queue, id, 50) do
      {:running, pid} -> Runner.stop_tree(pid)
      _ -> :ok
    end

    await_end(queue, id, 50)
  end

  # The command's pid, once its runner recorded it; `:ended` when the run has ended meanwhile.
  defp command_pid(queue, id, tries) do
    case Tickets.read(queue, id) do
      %{"state" => "running", "command_pid" => pid} when is_binary(pid) ->
        {:running, pid}

      %{"state" => "running"} when tries > 0 ->
        Process.sleep(100)
        command_pid(queue, id, tries - 1)

      %{"state" => "running"} ->
        :unknown

      _ ->
        :ended
    end
  end

  # The runner ends the ticket as the command dies; a runner that does not is stopped and the ticket ended here.
  defp await_end(queue, id, tries) do
    case Tickets.read(queue, id) do
      %{"state" => "running"} when tries > 0 ->
        Process.sleep(100)
        await_end(queue, id, tries - 1)

      %{"state" => "running"} ->
        Tickets.locked(queue, fn -> end_stuck(queue, id) end)

      _ ->
        :ok
    end
  end

  defp end_stuck(queue, id) do
    case Tickets.read(queue, id) do
      %{"state" => "running", "pid" => pid} = ticket ->
        if is_binary(pid) and pid != "",
          do: System.cmd("kill", ["-KILL", pid], stderr_to_stdout: true)

        Tickets.write(
          queue,
          Map.merge(ticket, %{
            "state" => "ended",
            "exit" => @superseded_exit,
            "ended" => System.os_time(:microsecond)
          })
        )

      _ ->
        :ok
    end
  end

  @doc """
  Blocks until run `id` ends and returns its exit code, 75 for a `lost` run,
  130 for a `superseded` one or 124 at `deadline_ms:`, which leaves the run
  where it is. It prints the last 40 lines of the run's log, or with
  `follow: true` the whole log as it grows.
  """
  @spec wait(String.t(), keyword()) :: {:ok, integer()} | {:error, String.t()}
  def wait(id, opts \\ []) do
    queue = dir()
    deadline = opts[:deadline_ms] && now_ms() + opts[:deadline_ms]

    if Tickets.read(queue, id),
      do: {:ok, watch(queue, id, deadline, if(opts[:follow], do: 0))},
      else: {:error, "no run with id #{id}"}
  end

  defp watch(queue, id, deadline, offset) do
    ticket = Tickets.locked(queue, fn -> queue |> tend(false) |> Enum.find(&(&1["id"] == id)) end)
    offset = follow(queue, id, offset)

    cond do
      ticket["state"] in @final ->
        if offset == nil, do: IO.write(tail(queue, id))
        IO.puts(:stderr, "heavy run #{id}: #{ending(ticket)}")
        code(ticket)

      deadline && now_ms() >= deadline ->
        IO.puts(:stderr, "heavy run #{id}: still #{ticket["state"]} at the deadline")
        @timeout_exit

      true ->
        Process.sleep(@poll_ms)
        watch(queue, id, deadline, offset)
    end
  end

  defp code(%{"state" => "lost"}), do: @lost_exit
  defp code(%{"state" => "superseded"}), do: @superseded_exit
  defp code(ticket), do: ticket["exit"]

  defp ending(%{"state" => "lost"}), do: "lost, its runner died before it ended"

  defp ending(%{"state" => "superseded"} = ticket),
    do: "superseded by #{String.slice(ticket["superseded_by"], 0, 8)}"

  defp ending(%{"timed_out" => true} = ticket), do: "timed out, exit #{ticket["exit"]}"
  defp ending(ticket), do: "exit #{ticket["exit"]}"

  defp follow(_queue, _id, nil), do: nil

  defp follow(queue, id, offset) do
    case File.open(Tickets.log_path(queue, id), [:read, :binary]) do
      {:ok, file} ->
        {:ok, _} = :file.position(file, offset)
        text = IO.binread(file, :eof)
        File.close(file)

        case text do
          text when is_binary(text) ->
            IO.write(text)
            offset + byte_size(text)

          _ ->
            offset
        end

      {:error, _} ->
        offset
    end
  end

  defp tail(queue, id) do
    case File.read(Tickets.log_path(queue, id)) do
      {:ok, text} ->
        text |> String.split("\n") |> Enum.take(-(@tail_lines + 1)) |> Enum.join("\n")

      {:error, _} ->
        ""
    end
  end

  @doc "The holders with their run time, then the queue in admission order."
  @spec status() :: String.t()
  def status do
    queue = dir()
    tickets = Tickets.locked(queue, fn -> tend(queue, false) end)
    now = System.os_time(:microsecond)
    running = Enum.filter(tickets, &(&1["state"] == "running"))
    queued = Enum.filter(tickets, &(&1["state"] == "queued"))

    holders =
      for ticket <- running,
          do:
            "  #{ticket["id"]}  running #{since(now, ticket["admitted"])}  #{Tickets.label(ticket)}"

    waiting =
      for {ticket, index} <- Enum.with_index(queued, 1) do
        after_id = if ticket["after"], do: "  after #{ticket["after"]}", else: ""

        "  #{index}. #{ticket["id"]}  waiting #{since(now, ticket["enqueued"])}#{after_id}  #{Tickets.label(ticket)}"
      end

    Enum.join(["holders:" | none(holders)] ++ ["queue:" | none(waiting)], "\n")
  end

  defp none([]), do: ["  none"]
  defp none(lines), do: lines

  defp since(now, then) do
    seconds = div(now - then, 1_000_000)
    "#{div(seconds, 60)}m #{String.pad_leading(Integer.to_string(rem(seconds, 60)), 2, "0")}s"
  end

  @doc """
  The boot pass (`testing/FR-1241`): in every queue of this account a run
  whose runner is gone is `lost`, and every queued run gets its runner back.
  """
  @spec boot() :: :ok
  def boot do
    for queue <- Path.wildcard(Path.join(Records.state_dir(), "gatehouse/queue-*")),
        File.dir?(queue),
        do: Tickets.locked(queue, fn -> tend(queue, true) end)

    :ok
  end

  @doc false
  @spec runner(Path.t()) :: no_return()
  def runner(path) do
    queue = Path.dirname(path)
    id = Path.basename(path, ".json")
    Runner.adopt_env(Tickets.read(queue, id))
    System.put_env("GATEHOUSE_HEAVY_PORT", Integer.to_string(Tickets.port_of(queue)))

    if Tickets.locked(queue, fn -> claim(queue, id) end) == :ok,
      do: run_admitted(queue, wait_seat(queue, id))

    System.halt(0)
  end

  defp claim(queue, id) do
    case Tickets.read(queue, id) do
      %{"state" => "queued", "pid" => pid} = ticket when pid in [nil, ""] ->
        Tickets.write(queue, Map.put(ticket, "pid", System.pid()))

      %{"state" => "queued"} = ticket ->
        if Tickets.alive?(ticket),
          do: :gone,
          else: Tickets.write(queue, Map.put(ticket, "pid", System.pid()))

      _ ->
        :gone
    end
  end

  defp wait_seat(queue, id) do
    case Tickets.locked(queue, fn -> admit(queue, id) end) do
      :wait ->
        Process.sleep(@poll_ms)
        wait_seat(queue, id)

      other ->
        other
    end
  end

  defp admit(queue, id) do
    tickets = tend(queue, false)
    mine = Enum.find(tickets, &(&1["id"] == id))

    cond do
      mine == nil or mine["state"] != "queued" or mine["pid"] != System.pid() ->
        :gone

      next(tickets)["id"] != id ->
        :wait

      true ->
        case HeavyRun.admit(Tickets.label(mine)) do
          :busy ->
            :wait

          {:ok, token, release} ->
            ticket = Map.put(mine, "admitted", System.os_time(:microsecond))
            :ok = Tickets.write(queue, Map.put(ticket, "state", "running"))
            {:ok, ticket, token, release}
        end
    end
  end

  defp run_admitted(_queue, :gone), do: :ok

  defp run_admitted(queue, {:ok, ticket, token, release}) do
    waited = div(ticket["admitted"] - ticket["enqueued"], 1000)
    if ticket["root"], do: HeavyRun.record_wait(ticket["root"], Tickets.label(ticket), waited)

    {code, extra} =
      try do
        DockerDisk.check!(ticket["root"] || ticket["cwd"])
        Runner.execute(ticket, token, &record_command(queue, ticket["id"], &1))
      rescue
        error ->
          IO.puts("heavy run: #{Exception.message(error)}")
          {1, %{}}
      end

    Tickets.locked(queue, fn ->
      fresh = Tickets.read(queue, ticket["id"])

      ended =
        Map.merge(extra, %{
          "exit" => exit_code(fresh, code),
          "ended" => System.os_time(:microsecond)
        })

      Tickets.write(queue, fresh |> Map.merge(ended) |> Map.put("state", "ended"))
    end)

    release.()
  end

  defp record_command(queue, id, pid) do
    Tickets.locked(queue, fn ->
      Tickets.write(queue, queue |> Tickets.read(id) |> Map.put("command_pid", pid))
    end)
  end

  # A cancelled run whose command died of TERM or KILL ends 130; one that exited on its own keeps its code.
  defp exit_code(%{"cancelling" => true}, code) when code in [@term_exit, @kill_exit],
    do: @superseded_exit

  defp exit_code(_ticket, code), do: code

  # Under the queue lock: a running ticket whose runner is gone is `lost`,
  # tickets ended a week ago go, and the first admissible ticket gets its
  # runner back if it has none; on `boot?` every queued ticket does, one
  # launched just before the reboot too. A second runner of a ticket finds
  # the first's pid when it claims and leaves.
  defp tend(queue, boot?) do
    now = System.os_time(:second)

    tickets =
      for ticket <- Tickets.all(queue), kept?(queue, ticket, now) do
        if ticket["state"] == "running" and not Tickets.alive?(ticket) do
          lost = Map.merge(ticket, %{"state" => "lost", "ended" => System.os_time(:microsecond)})
          :ok = Tickets.write(queue, lost)
          lost
        else
          ticket
        end
      end

    stalled = if boot?, do: queued(tickets), else: List.wrap(next(tickets))

    for ticket <- stalled,
        boot? or not starting?(ticket, now),
        not Tickets.alive?(ticket),
        do: Runner.launch(queue, ticket)

    Tickets.all(queue)
  end

  defp kept?(queue, %{"state" => state, "ended" => ended} = ticket, now)
       when state in @final do
    if now - div(ended, 1_000_000) > @keep_s do
      Tickets.remove(queue, ticket["id"])
      false
    else
      true
    end
  end

  defp kept?(_queue, _ticket, _now), do: true

  defp starting?(%{"pid" => pid, "launched" => launched}, now) when pid in [nil, ""],
    do: now - launched < @launch_grace_s

  defp starting?(_ticket, _now), do: false

  defp queued(tickets), do: Enum.filter(tickets, &(&1["state"] == "queued"))

  # The oldest queued ticket whose `after` run has ended, is lost or is gone.
  defp next(tickets) do
    states = Map.new(tickets, &{&1["id"], &1["state"]})

    tickets
    |> queued()
    |> Enum.find(&(states[&1["after"]] not in ["queued", "running"]))
  end

  defp now_ms, do: System.monotonic_time(:millisecond)
end
