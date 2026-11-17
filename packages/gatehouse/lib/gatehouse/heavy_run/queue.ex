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
  @tail_lines 40
  # The stop's grace, TERM to the guard's KILL 20 s on, and 30 s more.
  @cancel_wait_ms 50_000
  @hang_minutes 30
  @ends %{"timeout" => "timeout", "cancel" => "cancel", "hang" => "hung", "signal" => "signal"}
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
  """
  @spec enqueue([String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def enqueue(command, opts \\ [])

  def enqueue([executable | _] = command, opts) do
    queue = dir()

    case System.find_executable(executable) do
      nil ->
        {:error, "no executable named #{executable}"}

      path ->
        case hang_ms(opts[:root]) do
          {:ok, hang_ms} -> queue_run(queue, command, path, Keyword.put(opts, :hang_ms, hang_ms))
          error -> error
        end
    end
  end

  def enqueue([], _opts), do: {:error, "no command to run"}

  defp queue_run(queue, command, path, opts) do
    Tickets.locked(queue, fn ->
      if opts[:after] && !Tickets.read(queue, opts[:after]) do
        {:error, "no run with id #{opts[:after]}"}
      else
        supersede(queue, opts[:branch], opts[:sha], opts[:repo] || File.cwd!())
        {:ok, record(queue, command, path, opts)}
      end
    end)
  end

  # `heavy_run: [hang_minutes:]` of the root's `.gatehouse.exs`, read here so
  # the runner, which loads no project, needs no config (`testing/FR-1356`).
  defp hang_ms(root) do
    minutes = if root, do: DockerDisk.settings(root)[:hang_minutes], else: nil

    case minutes || @hang_minutes do
      minutes when is_number(minutes) and minutes >= 0 ->
        {:ok, round(minutes * 60_000)}

      other ->
        {:error, "heavy_run: [hang_minutes:] must be a number of minutes, got #{inspect(other)}"}
    end
  end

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

  defp record(queue, command, path, opts) do
    now = System.os_time(:microsecond)
    id = "#{now}-#{Base.encode16(:crypto.strong_rand_bytes(2), case: :lower)}"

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
      "hang_ms" => opts[:hang_ms],
      "enqueued" => now,
      "state" => "queued"
    }

    Runner.launch(queue, ticket)
    id
  end

  @doc """
  Ends run `id` with exit 130, its log and `wait` naming this process and
  `note:`. A queued run ends at once under the queue lock (`deployment/FR-393`),
  and its runner finds the ticket no longer queued and leaves. A running run
  gets a cancel request in its ticket, which its runner reads within a second
  and stops the run as a timeout does; this returns once the ticket is final
  (`testing/FR-1354`). A run that is `ended`, `lost` or `superseded` is
  refused and left as it is.
  """
  @spec cancel(String.t(), keyword()) :: :ok | {:error, String.t()}
  def cancel(id, opts \\ []) do
    queue = dir()
    request = Map.put(caller(), "note", opts[:note])

    result =
      Tickets.locked(queue, fn ->
        case Tickets.read(queue, id) do
          nil ->
            {:error, "no run with id #{id}"}

          %{"state" => "queued"} = ticket ->
            end_queued(queue, ticket, request)

          %{"state" => "running", "cancel" => %{}} ->
            :running

          %{"state" => "running"} = ticket ->
            :ok = Tickets.write(queue, Map.put(ticket, "cancel", request))
            :running

          %{"state" => state} ->
            {:error, "run #{id} is #{state}; only a queued or running run can be cancelled"}
        end
      end)

    if result == :running,
      do: stopped(queue, id, now_ms() + @cancel_wait_ms),
      else: result
  end

  # A queued run ends at once, the note in its log.
  defp end_queued(queue, ticket, request) do
    if note = request["note"],
      do: File.write!(Tickets.log_path(queue, ticket["id"]), note <> "\n", [:append])

    Tickets.write(
      queue,
      Map.merge(ticket, %{
        "state" => "ended",
        "exit" => @superseded_exit,
        "ended" => System.os_time(:microsecond),
        "ended_by" => "cancel",
        "cancel" => request
      })
    )
  end

  defp stopped(queue, id, deadline) do
    ticket = Tickets.locked(queue, fn -> queue |> tend(false) |> Enum.find(&(&1["id"] == id)) end)

    cond do
      ticket == nil or ticket["state"] in @final ->
        :ok

      now_ms() >= deadline ->
        {:error, "run #{id} is still running #{div(@cancel_wait_ms, 1000)} s after the cancel"}

      true ->
        Process.sleep(@poll_ms)
        stopped(queue, id, deadline)
    end
  end

  # This process as a cancel's record names it: its pid, command line and
  # working directory.
  defp caller do
    pid = System.pid()

    args =
      case File.read("/proc/#{pid}/cmdline") do
        {:ok, args} ->
          args |> String.replace(<<0>>, " ") |> String.trim()

        {:error, _} ->
          case System.cmd("ps", ["-ww", "-o", "args=", "-p", pid], stderr_to_stdout: true) do
            {args, 0} -> String.trim(args)
            _ -> nil
          end
      end

    %{"pid" => pid, "args" => args, "cwd" => File.cwd!()}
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

  defp ending(%{"ended_by" => "signal", "signal" => signal} = ticket),
    do: "signalled: #{signal["name"]} from #{sender(signal)}, exit #{ticket["exit"]}"

  defp ending(%{"ended_by" => "cancel", "cancel" => request} = ticket),
    do: "#{cancelled(request)}, exit #{ticket["exit"]}"

  defp ending(%{"ended_by" => "hang"} = ticket),
    do: "hung: #{quiet(ticket["hang_ms"])}, exit #{ticket["exit"]}"

  defp ending(ticket), do: "exit #{ticket["exit"]}"

  @doc false
  # The words of a hang, shared with the runner that stops the run.
  @spec quiet(non_neg_integer()) :: String.t()
  def quiet(hang_ms) do
    minutes = hang_ms / 60_000
    shown = if minutes == trunc(minutes), do: trunc(minutes), else: Float.round(minutes, 2)
    "printed nothing and used no CPU for #{shown} minutes"
  end

  @doc false
  # The log line of a cancel request, shared with the runner that stops the run.
  @spec cancelled(map()) :: String.t()
  def cancelled(request) do
    note = if request["note"], do: ": #{request["note"]}", else: ""
    "cancelled by #{sender(request)}#{note}"
  end

  # A process as a signal's or a cancel's record names it. A BEAM's command
  # line keeps what follows its `-extra`, and its last 200 bytes.
  defp sender(%{"pid" => pid} = record) when is_binary(pid) or is_integer(pid) do
    "pid #{pid} (#{shown(record["args"])}) in #{record["cwd"] || "gone"}"
  end

  defp sender(_record), do: "an unknown sender"

  defp shown(nil), do: "gone"

  defp shown(args) do
    args = args |> String.split(" -extra ") |> List.last()
    size = byte_size(args)
    if size > 200, do: "..." <> binary_part(args, size - 200, 200), else: args
  end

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
        Runner.execute(ticket, token, queue: queue)
      rescue
        error ->
          IO.puts("heavy run: #{Exception.message(error)}")
          {1, %{}}
      end

    ended = Map.merge(extra, %{"exit" => code, "ended" => System.os_time(:microsecond)})

    final =
      Tickets.locked(queue, fn ->
        final =
          queue |> Tickets.read(ticket["id"]) |> Map.merge(ended) |> Map.put("state", "ended")

        :ok = Tickets.write(queue, final)
        final
      end)

    if final["ended_by"] do
      IO.puts("heavy run: #{ending(final)}")
      record_end(final)
    end

    release.()
  end

  # A `heavy_end` event for each stop and signal, so a review counts them.
  defp record_end(%{"root" => root} = ticket) when is_binary(root) do
    data =
      %{
        "end" => @ends[ticket["ended_by"]],
        "exit" => ticket["exit"],
        "holder" => Gatehouse.Events.key(Tickets.label(ticket))
      }
      |> then(&if ticket["quiet_ms"], do: Map.put(&1, "quiet_ms", ticket["quiet_ms"]), else: &1)

    case Gatehouse.Events.append(root, "heavy_end", data, source: "heavy_run") do
      :ok -> :ok
      {:error, line} -> IO.puts("heavy run: #{line}")
    end
  end

  defp record_end(_ticket), do: :ok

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
