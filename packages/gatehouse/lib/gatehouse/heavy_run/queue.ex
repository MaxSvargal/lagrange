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
  a descendant sha on its branch (`deployment/FR-386`); `routed` while another
  seat runs it for this queue (`testing/FR-1347`), `claimed` while another
  seat runs it for this one under a lease (`testing/FR-1350`). A run is
  admitted only under the seat's load ceiling (`testing/FR-1348`), and each
  run that ends leaves a row in the seat's duration history
  (`Gatehouse.HeavyRun.Seat`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{DockerDisk, Records, Remote, Route, Seat}
  alias Gatehouse.HeavyRun.Seat.Sampler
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
  @route_ms 30_000
  @lease_s 300
  @refused_s 60
  @state_exit 2

  @doc "This machine's queue directory, one per first seat port."
  @spec dir() :: Path.t()
  def dir, do: Path.join(Records.state_dir(), "gatehouse/queue-#{HeavyRun.port()}")

  @doc """
  Records a run and starts its runner, returning its id at once. `after:` an
  id of a run that must end first; `timeout_ms:` the run's time from its
  admission; `root:` the checkout its wait event and disk floor are read in;
  `cwd:` the directory it runs in, the working directory by default; `pulled:`
  the seat it was pulled from, which keeps it here (`testing/FR-1350`);
  `branch:` and `sha:` the commit, superseding the queued runs of an ancestor
  sha of that branch but `main`, read in the repository `repo:` (or the cwd).
  With `supersede: true` each queued or running run of the same command and the same `root:` or `branch:`
  but `main` is cancelled first (`testing/FR-1325`).
  An enqueuer whose toolchain differs from the pins of `root:`'s `mise.toml`
  is refused as `{:environment, text}` before a ticket is taken
  (`testing/FR-1353`).
  """
  @spec enqueue([String.t()], keyword()) ::
          {:ok, String.t()} | {:error, String.t() | {:environment, String.t()}}
  def enqueue(command, opts \\ [])

  def enqueue([executable | _] = command, opts) do
    queue = dir()

    with {:path, path} when is_binary(path) <- {:path, System.find_executable(executable)},
         {:ok, hang_ms} <- hang_ms(opts[:root]),
         :ok <- toolchain(opts[:root] || opts[:cwd] || File.cwd!()) do
      opts = Keyword.put(opts, :hang_ms, hang_ms)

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

      # A running run got a cancel request; its runner stops it and ends the
      # ticket under the lock, so the wait is outside it.
      for id <- stops, do: stopped(queue, id, now_ms() + @cancel_wait_ms)
      result
    else
      {:path, nil} -> {:error, "no executable named #{executable}"}
      {:error, _} = refused -> refused
    end
  end

  def enqueue([], _opts), do: {:error, "no command to run"}

  # The toolchain preflight the run's gate would make, here before a ticket
  # is taken (`testing/FR-1353`): an enqueuer on other pins than `mise.toml`
  # learns it now, not after its wait.
  defp toolchain(root) do
    case Gatehouse.Preflight.Mise.check(root) do
      {:gaps, gaps} ->
        lines =
          Enum.map(gaps, fn {input, _fix} -> "  #{input} - fix: enqueue under mise exec --" end)

        {:error,
         {:environment,
          Enum.join(
            ["environment: the toolchain is not the one mise.toml pins, no ticket taken" | lines],
            "\n"
          )}}

      _ ->
        :ok
    end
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

  defp new_id,
    do:
      "#{System.os_time(:microsecond)}-#{Base.encode16(:crypto.strong_rand_bytes(2), case: :lower)}"

  # Under the queue lock (`testing/FR-1325`): each queued or running run of the same command that is not on `main`
  # and shares the new run's worktree root or its branch is cancelled with a note naming `new_id`. Returns the ids
  # of the running ones, which got a cancel request the caller waits on once the lock is free.
  defp supersede_key(queue, command, opts, new_id) do
    request = Map.put(caller(), "note", "superseded by #{new_id}")

    for %{"state" => state} = ticket <- Tickets.all(queue),
        state in ["queued", "running"],
        ticket["command"] == command,
        ticket["branch"] != "main",
        same_key?(ticket, opts),
        cancel_locked(queue, ticket, request) == :running,
        do: ticket["id"]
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
      "cwd" => opts[:cwd] || File.cwd!(),
      "pulled" => opts[:pulled],
      "root" => opts[:root],
      "env" => Runner.env_names(),
      "after" => opts[:after],
      "branch" => opts[:branch],
      "sha" => opts[:sha],
      "timeout_ms" => opts[:timeout_ms],
      "kind" => Seat.kind(command),
      "hang_ms" => opts[:hang_ms],
      "enqueued" => now,
      "state" => "queued"
    }

    Runner.launch(queue, ticket)
    id
  end

  @doc """
  Ends run `id` with exit 130, its log and `wait` naming this process and
  `note:` (`deployment/FR-393`, `testing/FR-1324`, `testing/FR-1354`). A
  queued run ends at once under the queue lock, and its runner finds the
  ticket no longer queued and leaves. A running run gets a cancel request in
  its ticket, which its runner reads within a second: it stops the command and
  every process it started (TERM, then KILL after the grace), frees its seat
  and ends the ticket; this returns once the ticket is final. `before_signal:`
  is a function called after the run is found running and before the request
  is written: a run that ends by itself meanwhile keeps its own exit code. A
  run that is `ended`, `lost` or `superseded` is refused and left as it is.
  """
  @spec cancel(String.t(), keyword()) :: :ok | {:error, String.t()}
  def cancel(id, opts \\ []) do
    queue = dir()
    request = Map.put(caller(), "note", opts[:note])
    hook = opts[:before_signal]

    result =
      Tickets.locked(queue, fn ->
        case Tickets.read(queue, id) do
          nil -> {:error, "no run with id #{id}"}
          %{"state" => "running"} when is_function(hook, 0) -> :hook
          ticket -> cancel_locked(queue, ticket, request)
        end
      end)

    result =
      if result == :hook do
        hook.()

        Tickets.locked(queue, fn ->
          case Tickets.read(queue, id) do
            %{"state" => "running"} = ticket -> cancel_locked(queue, ticket, request)
            _ended -> :ok
          end
        end)
      else
        result
      end

    if result == :running,
      do: stopped(queue, id, now_ms() + @cancel_wait_ms),
      else: result
  end

  # Under the queue lock: a queued run ends at once; a running one gets the
  # request, `:running` for the caller to wait on.
  defp cancel_locked(queue, %{"state" => "queued"} = ticket, request),
    do: end_queued(queue, ticket, request)

  defp cancel_locked(_queue, %{"state" => "running", "cancel" => %{}}, _request), do: :running

  defp cancel_locked(queue, %{"state" => "running"} = ticket, request) do
    :ok = Tickets.write(queue, Map.put(ticket, "cancel", request))
    :running
  end

  defp cancel_locked(_queue, %{"id" => id, "state" => state}, _request),
    do: {:error, "run #{id} is #{state}; only a queued or running run can be cancelled"}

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

  # The note last, so a supersede's log ends with `superseded by <new id>` (`testing/FR-1325`).
  defp ending(%{"ended_by" => "cancel", "cancel" => request} = ticket),
    do: "exit #{ticket["exit"]}, #{cancelled(request)}"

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
  # line keeps what follows its `-extra`, and its last 200 bytes. Its
  # whitespace runs become one space, so the record stays on one log line:
  # Linux reads the arguments of `elixir -e` with their newlines.
  defp sender(%{"pid" => pid} = record) when is_binary(pid) or is_integer(pid) do
    "pid #{pid} (#{shown(record["args"])}) in #{record["cwd"] || "gone"}"
  end

  defp sender(_record), do: "an unknown sender"

  defp shown(nil), do: "gone"

  defp shown(args) do
    args = args |> String.split(" -extra ") |> List.last() |> String.replace(~r/\s+/, " ")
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
    running = Enum.filter(tickets, &(&1["state"] in ["running", "routed", "claimed"]))
    queued = Enum.filter(tickets, &(&1["state"] == "queued"))

    holders =
      for(
        ticket <- running,
        do:
          "  #{ticket["id"]}  #{where(ticket)} #{since(now, ticket["admitted"] || ticket["enqueued"])}  #{Tickets.label(ticket)}"
      ) ++ seat_lines(running)

    waiting =
      for {ticket, index} <- Enum.with_index(queued, 1) do
        after_id = if ticket["after"], do: "  after #{ticket["after"]}", else: ""

        line =
          "  #{index}. #{ticket["id"]}  waiting #{since(now, ticket["enqueued"])}#{after_id}  #{Tickets.label(ticket)}"

        if ticket["waiting"], do: line <> "\n     waiting: #{ticket["waiting"]}", else: line
      end

    Enum.join(["holders:" | none(holders)] ++ ["queue:" | none(waiting)], "\n")
  end

  # Every held seat but those a running ticket's runner holds, which keep the
  # ticket's line (`testing/FR-1415`).
  defp seat_lines(running) do
    runners = for ticket <- running, ticket["state"] == "running", do: to_string(ticket["pid"])

    for {_port, record} = seat <- Records.held(),
        to_string((record || %{})["pid"]) not in runners,
        do: "  " <> Records.line(seat)
  end

  defp where(%{"state" => "routed"} = ticket), do: "routed to #{ticket["seat"]}"
  defp where(%{"state" => "claimed"} = ticket), do: "claimed by #{ticket["claimed_by"]}"
  defp where(_ticket), do: "running"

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
    ticket = Tickets.read(queue, id) || %{}
    Process.put(:heavy_ceiling, Seat.ceiling(ticket["root"] || ticket["cwd"] || File.cwd!()))

    if Tickets.locked(queue, fn -> take_runner(queue, id) end) == :ok,
      do: run_admitted(queue, wait_seat(queue, id))

    System.halt(0)
  end

  defp take_runner(queue, id) do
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
    decision = route(queue, id)

    case Tickets.locked(queue, fn -> admit(queue, id, decision) end) do
      :wait ->
        Process.sleep(@poll_ms)
        wait_seat(queue, id)

      other ->
        other
    end
  end

  defp admit(queue, id, decision) do
    tickets = tend(queue, false)
    mine = Enum.find(tickets, &(&1["id"] == id))

    cond do
      mine == nil or mine["state"] != "queued" or mine["pid"] != System.pid() ->
        :gone

      match?({:remote, _}, decision) and routable?(tickets, mine) ->
        {:remote, seat} = decision
        now = System.os_time(:microsecond)
        ticket = Map.merge(mine, %{"state" => "routed", "seat" => seat.name, "admitted" => now})
        :ok = Tickets.write(queue, Map.delete(ticket, "waiting"))
        {:routed, ticket, seat}

      true ->
        mine = if decision == :local, do: mark(queue, mine, "route", "local"), else: mine
        admit_local(queue, tickets, mine)
    end
  end

  defp admit_local(queue, tickets, mine) do
    over = Seat.over(Seat.load(), Process.get(:heavy_ceiling) || Seat.ceiling())

    cond do
      next(tickets)["id"] != mine["id"] ->
        :wait

      over != nil ->
        mark(queue, mine, "waiting", over)
        :wait

      true ->
        case HeavyRun.admit(Tickets.label(mine)) do
          {:busy, port} ->
            mark(queue, mine, "waiting", Records.held_by(port))
            :wait

          {:ok, token, release} ->
            ticket =
              mine |> Map.put("admitted", System.os_time(:microsecond)) |> Map.delete("waiting")

            :ok = Tickets.write(queue, Map.put(ticket, "state", "running"))
            {:ok, ticket, token, release}
        end
    end
  end

  # Under the queue lock: `ticket` with `key` set to `value`, written when it changes.
  defp mark(queue, ticket, key, value) do
    if ticket[key] == value do
      ticket
    else
      ticket = Map.put(ticket, key, value)
      :ok = Tickets.write(queue, ticket)
      ticket
    end
  end

  # A run may go to another seat once each queued run before it stays here.
  defp routable?(tickets, mine) do
    tickets
    |> queued()
    |> Enum.take_while(&(&1["id"] != mine["id"]))
    |> Enum.all?(&(&1["route"] == "local"))
  end

  # Outside the queue lock, since it may ask other seats: where the run would
  # finish first, nil when no other seat is named or may take it now. The
  # decision holds 30 s, and its line goes to the run's log when it changes.
  defp route(queue, id) do
    tickets = Tickets.all(queue)
    mine = Enum.find(tickets, &(&1["id"] == id))
    root = mine && (mine["root"] || mine["cwd"])
    kind = mine && Seat.ticket_kind(mine)

    with %{"state" => "queued", "pulled" => nil} <- Map.put_new(mine || %{}, "pulled", nil),
         [_ | _] = seats <- remote_seats(root),
         gate when is_binary(gate) <- Remote.gate(kind),
         true <- (mine["route_after"] || 0) <= System.os_time(:second),
         true <- routable?(tickets, mine) do
      cached(fn -> decide(tickets, mine, root, kind, seats) end)
    else
      _ -> nil
    end
  end

  defp remote_seats(root) do
    with nil <- Process.get(:heavy_seats) do
      seats = Remote.seats(root)
      Process.put(:heavy_seats, seats)
      seats
    end
  end

  defp cached(fun) do
    now = System.monotonic_time(:millisecond)

    case Process.get(:heavy_route) do
      {at, decision} when now - at < @route_ms ->
        decision

      _ ->
        decision = fun.()
        Process.put(:heavy_route, {now, decision})
        decision
    end
  end

  defp decide(tickets, mine, root, kind, seats) do
    local = Seat.report(root, ceiling: Process.get(:heavy_ceiling))

    ahead =
      tickets
      |> queued()
      |> Enum.take_while(&(&1["id"] != mine["id"]))
      |> Enum.map(&Seat.ticket_kind/1)

    remotes = for seat <- seats, do: {seat, Remote.report(seat)}
    {decision, line} = Route.decide(kind, local, ahead, remotes)

    if Process.get(:heavy_route_line) != line do
      Process.put(:heavy_route_line, line)
      IO.puts("heavy run #{mine["id"]}: #{line}")
    end

    decision
  end

  defp run_admitted(_queue, :gone), do: :ok

  defp run_admitted(queue, {:routed, ticket, seat}) do
    case Remote.run(ticket, seat) do
      {:ran, code} ->
        Tickets.locked(queue, fn ->
          ended = %{"exit" => code, "ended" => System.os_time(:microsecond), "state" => "ended"}
          Tickets.write(queue, queue |> Tickets.read(ticket["id"]) |> Map.merge(ended))
        end)

      {:refused, reason} ->
        IO.puts("heavy run #{ticket["id"]}: #{seat.name} #{reason}; it waits for a seat here")

        Tickets.locked(queue, fn ->
          back = %{
            "state" => "queued",
            "route" => "local",
            "route_after" => System.os_time(:second) + @refused_s
          }

          Tickets.write(
            queue,
            queue |> Tickets.read(ticket["id"]) |> Map.merge(back) |> Map.delete("seat")
          )
        end)

        Process.delete(:heavy_route)
        run_admitted(queue, wait_seat(queue, ticket["id"]))
    end
  end

  defp run_admitted(queue, {:ok, ticket, token, release}) do
    waited = div(ticket["admitted"] - ticket["enqueued"], 1000)
    if ticket["root"], do: HeavyRun.record_wait(ticket["root"], Tickets.label(ticket), waited)

    sampler = Sampler.start()
    started = System.monotonic_time(:millisecond)

    {code, extra} =
      try do
        DockerDisk.check!(ticket["root"] || ticket["cwd"])
        Runner.execute(ticket, token, queue: queue)
      rescue
        error ->
          IO.puts("heavy run: #{Exception.message(error)}")
          {1, %{}}
      end

    load_max = Sampler.max_since(sampler, started)
    Sampler.stop(sampler)
    seconds = (System.monotonic_time(:millisecond) - started) / 1000
    ended = Map.merge(extra, %{"exit" => code, "ended" => System.os_time(:microsecond)})

    final =
      Tickets.locked(queue, fn ->
        Seat.record(Seat.ticket_kind(ticket), seconds, code, load_max)

        final =
          queue |> Tickets.read(ticket["id"]) |> Map.merge(ended) |> Map.put("state", "ended")

        :ok = Tickets.write(queue, final)
        final
      end)

    # The ending is the log's last line, so a supersede's note ends it (`testing/FR-1325`).
    if final["ended_by"] do
      record_end(final)
      IO.puts("heavy run: #{ending(final)}")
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
        cond do
          ticket["state"] in ["running", "routed"] and not Tickets.alive?(ticket) ->
            lost =
              Map.merge(ticket, %{"state" => "lost", "ended" => System.os_time(:microsecond)})

            :ok = Tickets.write(queue, lost)
            lost

          ticket["state"] == "claimed" and now - (ticket["lease"] || 0) > @lease_s ->
            lapsed(queue, ticket)

          true ->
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

  # A claim whose puller stopped renewing: the run is queued again in its
  # first place, its enqueue time unchanged, and the puller's settle is refused.
  defp lapsed(queue, ticket) do
    note =
      "heavy run #{ticket["id"]}: the lease of #{ticket["claimed_by"]} lapsed; queued again\n"

    File.write!(Tickets.log_path(queue, ticket["id"]), note, [:append])

    back =
      ticket
      |> Map.merge(%{"state" => "queued", "lapsed_by" => ticket["claimed_by"], "pid" => nil})
      |> Map.drop(["claimed_by", "lease", "admitted"])

    :ok = Tickets.write(queue, back)
    back
  end

  @doc """
  Claims the queued run `id` for the seat `by` (`testing/FR-1350`) under a
  lease of #{@lease_s} s, returning the ticket; any other state is refused,
  naming it, with exit #{@state_exit} from the task.
  """
  @spec claim(String.t(), String.t()) :: {:ok, map()} | {:error, String.t()}
  def claim(id, by) do
    on(id, "queued", fn queue, ticket ->
      now = System.os_time(:second)

      claimed =
        ticket
        |> Map.merge(%{
          "state" => "claimed",
          "claimed_by" => by,
          "lease" => now,
          "admitted" => System.os_time(:microsecond)
        })
        |> Map.drop(["lapsed_by", "waiting"])

      :ok = Tickets.write(queue, claimed)
      {:ok, claimed}
    end)
  end

  @doc "Renews the lease of `by` on the claimed run `id`."
  @spec renew(String.t(), String.t()) :: {:ok, map()} | {:error, String.t()}
  def renew(id, by) do
    on(id, "claimed", by, fn queue, ticket ->
      renewed = Map.put(ticket, "lease", System.os_time(:second))
      :ok = Tickets.write(queue, renewed)
      {:ok, renewed}
    end)
  end

  @doc """
  Ends the run `id` that `by` claimed with `exit` and `log` appended to its
  log; a green gate run of a sha records that sha's pass as imported from `by`.
  """
  @spec settle(String.t(), String.t(), integer(), String.t()) ::
          {:ok, map()} | {:error, String.t()}
  def settle(id, by, exit, log) do
    on(id, "claimed", by, fn queue, ticket ->
      File.write!(Tickets.log_path(queue, id), log, [:append])

      ended =
        Map.merge(ticket, %{
          "state" => "ended",
          "exit" => exit,
          "ended" => System.os_time(:microsecond)
        })

      :ok = Tickets.write(queue, ended)
      if exit == 0, do: import_pass(ticket, by)
      {:ok, ended}
    end)
  end

  defp on(id, state, by \\ nil, fun) do
    queue = dir()

    Tickets.locked(queue, fn ->
      tickets = tend(queue, false)

      case Enum.find(tickets, &(&1["id"] == id)) do
        nil ->
          {:error, "no run with id #{id}"}

        %{"state" => "queued", "lapsed_by" => ^by} when by != nil ->
          {:error, "run #{id} is queued: the lease of #{by} lapsed"}

        %{"state" => ^state} = ticket ->
          if by == nil or ticket["claimed_by"] == by,
            do: fun.(queue, ticket),
            else: {:error, "run #{id} is claimed by #{ticket["claimed_by"]}, not #{by}"}

        %{"state" => other} ->
          {:error, "run #{id} is #{other}, not #{state}"}
      end
    end)
  end

  @doc "The exit code `mix gatehouse.heavy` gives a refused claim, renewal or settle."
  @spec state_exit() :: pos_integer()
  def state_exit, do: @state_exit

  # The `mix gatehouse.passed.import` row (`testing/FR-1111`): the pass of
  # the ticket's sha, proved on the seat `by`.
  defp import_pass(%{"sha" => sha, "root" => root} = ticket, by)
       when is_binary(sha) and is_binary(root) do
    with gate when gate != nil <- Remote.gate(Seat.ticket_kind(ticket)),
         false <- String.starts_with?(gate, "step:"),
         {tree, 0} <-
           System.cmd("git", ["rev-parse", sha <> "^{tree}"], cd: root, stderr_to_stdout: true) do
      ledger = Gatehouse.Gates.ledger(gate, root)
      File.mkdir_p!(Path.dirname(ledger))
      File.write!(ledger, "#{gate}\t#{sha}\t#{String.trim(tree)}\tfrom:#{by}\n", [:append])
    end

    :ok
  end

  defp import_pass(_ticket, _by), do: :ok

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
