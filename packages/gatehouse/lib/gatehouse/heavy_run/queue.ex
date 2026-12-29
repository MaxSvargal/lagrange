defmodule Gatehouse.HeavyRun.Queue do
  @moduledoc """
  Heavy runs queued first come, first served (`testing/FR-1239` to
  `testing/FR-1241`), hotfixes first, then re-proofs with a bound of two in
  a row ahead of a waiting whole run (`testing/FR-1299`). A run is a ticket, `ID.json` in the queue directory
  beside the seat records (`Gatehouse.HeavyRun.Queue.Tickets`), and a runner
  started at enqueue (`Gatehouse.HeavyRun.Queue.Runner`): it waits until its
  ticket is the oldest admissible one and a seat is free, takes the seat as
  `Gatehouse.HeavyRun` does, runs the command with its timeout counted from
  then, and writes the exit code into the ticket, all under the queue lock. A
  ticket is `queued`, `running`, `ended`, `lost` or `superseded`, by a run of
  a descendant sha on its branch (`deployment/FR-386`); `routed` while another
  seat runs it for this queue (`testing/FR-1347`), `claimed` while another
  seat runs it for this one under a lease (`testing/FR-1350`). A run is
  admitted only under the seat's load ceiling (`testing/FR-1348`) and while
  `Gatehouse.HeavyRun.Room` has room for it (`testing/FR-9330`), and each
  run that ends leaves a row in the seat's duration history
  (`Gatehouse.HeavyRun.Seat`). A head the ceiling keeps back with a seat
  free is aged after `heavy: [starve_after_s:]`, published as `aged.json`
  so light work holds, and admitted over the ceiling at twice that
  (`testing/FR-1408`). The head a busy seat keeps back starts as the guest of
  a holder that left its seat idle (`testing/FR-1512`).
  A command that finds no room of its own writes why to the file
  `GATEHOUSE_HEAVY_NO_ROOM` names and ends: its seat is free again and its ticket is
  queued as before, asked again a few seconds later (`deployment/FR-361`).
  A run enqueued under `GATEHOUSE_HEAVY_CLASS=main` or `land`, as
  `lagrange-lane-gate --class` sets it, heads the queue before
  every other run, `main` first, and takes a free seat over the ceiling.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{DockerDisk, RawIO, Records, Remote, Room, Route, Seat}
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
  @no_room_s 5
  @lost 255
  @state_exit 2
  @starve_after_s 900
  @aged_refresh_ms 15_000
  @aged_fresh_s 60
  @abandon_after_s 300
  # The heavy wall time of a lane-gate seat (deployment/FR-448), a run's bound when its enqueuer gives none.
  @wall_s 14_400
  @reproof_streak 2

  @doc "This machine's queue directory, one per first seat port."
  @spec dir() :: Path.t()
  def dir, do: Path.join(Records.state_dir(), "gatehouse/queue-#{HeavyRun.port()}")

  @doc """
  Records a run and starts its runner, returning its id at once. `after:` an
  id of a run that must end first; `timeout_ms:` the run's time from its
  admission, else `heavy: [wall_s:]` (14400, `nil` for none,
  `testing/FR-9163`); `root:` the checkout its wait event and disk floor are
  read in;
  `cwd:` the directory it runs in, the working directory by default; `pulled:`
  the seat it was pulled from, which keeps it here (`testing/FR-1350`);
  `branch:` and `sha:` the commit, superseding the queued runs of an ancestor
  sha of that branch but `main`, read in the repository `repo:` (or the cwd),
  but never the run named by `after:`, whose base refresh this one is
  (`deployment/FR-408`).
  `hotfix: true` marks the ticket, admitted before any ticket that is not one
  (`testing/FR-1499`).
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
         {:ok, starve} <- heavy_seconds(opts[:root], :starve_after_s, @starve_after_s),
         {:ok, abandon} <- heavy_seconds(opts[:root], :abandon_after_s, @abandon_after_s),
         {:ok, wall} <- heavy_seconds(opts[:root], :wall_s, @wall_s),
         :ok <- toolchain(opts[:root] || opts[:cwd] || File.cwd!()) do
      opts =
        opts
        |> Keyword.merge(hang_ms: hang_ms, starve_after_s: starve, abandon_after_s: abandon)
        |> Keyword.put(:timeout_ms, opts[:timeout_ms] || (wall && wall * 1000))

      {result, stops} =
        Tickets.locked(queue, fn ->
          if opts[:after] && !Tickets.read(queue, opts[:after]) do
            {{:error, "no run with id #{opts[:after]}"}, []}
          else
            supersede(queue, opts[:branch], opts[:sha], opts[:repo] || File.cwd!(), opts[:after])
            id = new_id()
            stops = if opts[:supersede], do: supersede_key(queue, command, opts, id), else: []
            {{:ok, record(queue, id, command, path, opts)}, stops}
          end
        end)

      # ⚠️ The runner stops the run and ends the ticket under the lock, so the wait is outside it.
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
  @doc false
  @spec hang_ms(Path.t() | nil) :: {:ok, non_neg_integer()} | {:error, String.t()}
  def hang_ms(root) do
    minutes = if root, do: DockerDisk.settings(root)[:hang_minutes], else: nil

    case minutes || @hang_minutes do
      minutes when is_number(minutes) and minutes >= 0 ->
        {:ok, round(minutes * 60_000)}

      other ->
        {:error, "heavy_run: [hang_minutes:] must be a number of minutes, got #{inspect(other)}"}
    end
  end

  # `heavy: [starve_after_s:]` (`testing/FR-1408`) or `heavy: [abandon_after_s:]`
  # (`testing/FR-1410`) of the root's `.gatehouse.exs`, `default` when unset,
  # read here as `hang_ms/1` is; `nil` turns the rule off. Unvalidated, as
  # `DockerDisk.settings/1` reads its keys.
  defp heavy_seconds(root, key, default) do
    file = root && Gatehouse.Config.path(root)
    {config, _} = if file && File.regular?(file), do: Code.eval_file(file), else: {[], []}
    heavy = if is_list(config[:heavy]), do: config[:heavy], else: []

    case Keyword.fetch(heavy, key) do
      :error ->
        {:ok, default}

      {:ok, nil} ->
        {:ok, nil}

      {:ok, seconds} when is_integer(seconds) and seconds > 0 ->
        {:ok, seconds}

      {:ok, other} ->
        {:error,
         "heavy: [#{key}:] must be a whole number of seconds or nil, got #{inspect(other)}"}
    end
  end

  # ⚠️ Under the queue lock.
  defp supersede(_queue, branch, sha, _repo, _kept) when branch in [nil, "main"] or sha == nil,
    do: :ok

  defp supersede(queue, branch, sha, repo, kept) do
    for %{"state" => "queued", "branch" => ^branch, "sha" => older} = ticket <- Tickets.all(queue),
        is_binary(older) and older != sha and ticket["id"] != kept,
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
      "hotfix" => opts[:hotfix] == true,
      "class" => if(opts[:class] == "reproof", do: "reproof", else: "whole"),
      "repo" => opts[:repo],
      "end_hook" => opts[:end_hook],
      "timeout_ms" => opts[:timeout_ms],
      "kind" => opts[:kind] || Seat.kind(command),
      "gate_class" => Gatehouse.Config.env("GATEHOUSE_HEAVY_CLASS"),
      "hang_ms" => opts[:hang_ms],
      "starve_after_s" => opts[:starve_after_s],
      "abandon_after_s" => opts[:abandon_after_s],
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

  # ⚠️ Under the queue lock; `:running` is for the caller to wait on outside it.
  defp cancel_locked(queue, %{"state" => "queued"} = ticket, request),
    do: end_queued(queue, ticket, request)

  defp cancel_locked(_queue, %{"state" => "running", "cancel" => %{}}, _request), do: :running

  defp cancel_locked(queue, %{"state" => "running"} = ticket, request) do
    :ok = Tickets.write(queue, Map.put(ticket, "cancel", request))
    :running
  end

  defp cancel_locked(_queue, %{"id" => id, "state" => state}, _request),
    do: {:error, "run #{id} is #{state}; only a queued or running run can be cancelled"}

  defp end_queued(queue, ticket, request) do
    withdraw(queue, ticket["id"])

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

    if Tickets.read(queue, id) do
      # The waiter of `testing/FR-1410`: in the ticket while this waits.
      pid = System.pid()
      waiter = %{"pid" => pid, "started" => started(pid)}

      try do
        {:ok, watch(queue, id, deadline, if(opts[:follow], do: 0), waiter, false)}
      after
        Tickets.locked(queue, fn -> leave(queue, id, waiter) end)
      end
    else
      {:error, "no run with id #{id}"}
    end
  end

  defp watch(queue, id, deadline, offset, waiter, announced) do
    ticket =
      Tickets.locked(queue, fn ->
        queue |> tend(false) |> Enum.find(&(&1["id"] == id)) |> join(queue, waiter)
      end)

    announced = announce(id, ticket, announced)
    offset = follow(queue, id, offset)

    cond do
      ticket["state"] in @final ->
        if offset == nil, do: RawIO.write(tail(queue, id))
        IO.puts(:stderr, "heavy run #{id}: #{ending(ticket)}")
        code(ticket)

      deadline && now_ms() >= deadline ->
        IO.puts(:stderr, "heavy run #{id}: still #{ticket["state"]} at the deadline")
        @timeout_exit

      true ->
        Process.sleep(@poll_ms)
        watch(queue, id, deadline, offset, waiter, announced)
    end
  end

  # `deployment/FR-560`: once, when the queue has admitted the run, before any of its output.
  defp announce(_id, _ticket, true), do: true

  defp announce(id, ticket, false) do
    if ticket["state"] == "running" or (ticket["state"] in @final and ticket["admitted"] != nil) do
      IO.puts(:stderr, "heavy run #{id}: running")
      true
    else
      false
    end
  end

  # ⚠️ Under the queue lock; `waiter` is added again should a pass have taken it for gone.
  defp join(%{"state" => state} = ticket, queue, waiter) when state in ["queued", "running"] do
    waiters = ticket["waiters"] || []

    if waiter in waiters do
      ticket
    else
      ticket =
        Map.merge(ticket, %{
          "waiters" => waiters ++ [waiter],
          "waited" => true,
          "last_waiter_at" => System.os_time(:second)
        })

      :ok = Tickets.write(queue, ticket)
      ticket
    end
  end

  defp join(ticket, _queue, _waiter), do: ticket

  defp leave(queue, id, waiter) do
    case Tickets.read(queue, id) do
      %{"waiters" => [_ | _] = waiters} = ticket ->
        if waiter in waiters do
          left = %{"waiters" => waiters -- [waiter], "last_waiter_at" => System.os_time(:second)}
          :ok = Tickets.write(queue, Map.merge(ticket, left))
        end

      _ ->
        :ok
    end

    :ok
  end

  # A process's start time, so a reused pid is not taken for the waiter it
  # replaced (`testing/FR-1410/S5`): field 22 of `/proc/PID/stat`, else `ps`.
  defp started(pid) do
    case File.read("/proc/#{pid}/stat") do
      {:ok, stat} ->
        stat |> String.split(")") |> List.last() |> String.split() |> Enum.at(19)

      {:error, _} ->
        case System.cmd("ps", ["-o", "lstart=", "-p", to_string(pid)], stderr_to_stdout: true) do
          {out, 0} -> String.trim(out)
          _ -> nil
        end
    end
  end

  defp waiting?(%{"pid" => pid, "started" => started}) when is_binary(started),
    do: started(pid) == started

  defp waiting?(_waiter), do: false

  # Under the queue lock (`testing/FR-1410`): a queued ticket waited on whose
  # waiters are all gone for `abandon_after_s` is cancelled; gone waiters
  # leave the ticket, and the time it has had none counts from then.
  defp abandon(queue, %{"state" => "queued", "waited" => true} = ticket, now) do
    waiters = ticket["waiters"] || []
    live = Enum.filter(waiters, &waiting?/1)

    ticket =
      if live == waiters do
        ticket
      else
        pruned = Map.merge(ticket, %{"waiters" => live, "last_waiter_at" => now})
        :ok = Tickets.write(queue, pruned)
        pruned
      end

    grace = Map.get(ticket, "abandon_after_s", @abandon_after_s)
    since = ticket["last_waiter_at"] || div(ticket["enqueued"], 1_000_000)

    if live == [] and is_integer(grace) and now - since >= grace do
      request = Map.put(caller(), "note", "abandoned: no live waiter within #{grace} s")
      :ok = end_queued(queue, ticket, request)
      Tickets.read(queue, ticket["id"])
    else
      ticket
    end
  end

  defp abandon(_queue, ticket, _now), do: ticket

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
  # ⚠️ Shared with the runner that stops the run.
  @spec quiet(non_neg_integer()) :: String.t()
  def quiet(hang_ms) do
    minutes = hang_ms / 60_000
    shown = if minutes == trunc(minutes), do: trunc(minutes), else: Float.round(minutes, 2)
    "printed nothing and used no CPU for #{shown} minutes"
  end

  @doc false
  # ⚠️ Shared with the runner that stops the run.
  @spec cancelled(map()) :: String.t()
  def cancelled(request) do
    note = if request["note"], do: ": #{request["note"]}", else: ""
    "cancelled by #{sender(request)}#{note}"
  end

  # ⚠️ Linux reads the arguments of `elixir -e` with their newlines: whitespace runs become
  # one space, so the record stays on one log line.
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
            RawIO.write(text)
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

    queued = queued(tickets)

    held = Records.held()

    holders =
      for(
        ticket <- running,
        do:
          "  #{ticket["id"]}  #{where(ticket)} #{since(now, ticket["admitted"] || ticket["enqueued"])}  #{class(ticket)}  #{Tickets.label(ticket)}#{guest(ticket, held)}"
      ) ++ seat_lines(running, held)

    waiting =
      for {ticket, index} <- Enum.with_index(queued, 1) do
        after_id = if ticket["after"], do: "  after #{ticket["after"]}", else: ""

        line =
          "  #{index}. #{ticket["id"]}  waiting #{since(now, ticket["enqueued"])}#{after_id}  #{class(ticket)}  #{Tickets.label(ticket)}#{if ticket["hotfix"], do: "  hotfix", else: ""}  #{waiters(ticket, now)}"

        if ticket["waiting"],
          do: line <> "\n     waiting: #{ticket["waiting"]}#{aging(ticket, now)}",
          else: line
      end

    seat = Gatehouse.Seat.status(HeavyRun.seat_opts())
    Enum.join(["holders:" | none(holders)] ++ ["queue:" | none(waiting)] ++ seat, "\n")
  end

  # A ticket written before classes is a whole run (`testing/FR-1299`).
  defp class(ticket), do: ticket["class"] || "whole"

  # A queued ticket's waiters as `status` names them (`testing/FR-1410`).
  defp waiters(%{"waiters" => [_ | _] = waiters}, _now),
    do: "waiters: " <> Enum.map_join(waiters, ", ", & &1["pid"])

  defp waiters(%{"waited" => true, "last_waiter_at" => at}, now) when is_integer(at),
    do: "no waiter for #{since(now, at * 1_000_000)}"

  defp waiters(_ticket, _now), do: "never waited on"

  # The aged part of a waiting line (`testing/FR-1408/S5`), `now` in microseconds.
  defp aging(%{"load_wait_since" => since} = ticket, now) when is_integer(since) do
    kept = div(now - since, 1_000_000)

    case starve_after(ticket) do
      starve when is_integer(starve) and kept >= starve ->
        "; aged #{kept} s, light work held, admitted at the latest in #{max(2 * starve - kept, 0)} s"

      _ ->
        ""
    end
  end

  defp aging(_ticket, _now), do: ""

  # Every held seat but those a running ticket's runner holds, which keep the
  # ticket's line (`testing/FR-1415`).
  defp seat_lines(running, held) do
    runners = for ticket <- running, ticket["state"] == "running", do: to_string(ticket["pid"])

    for {_port, record} = seat <- held,
        to_string((record || %{})["pid"]) not in runners,
        do: "  " <> Records.line(seat)
  end

  defp guest(%{"guest_of" => %{"label" => label, "pid" => pid}}, held) do
    if Enum.any?(held, fn {_port, record} -> record["pid"] == pid end),
      do: "  guest of #{label}, pid #{pid}",
      else: ""
  end

  defp guest(_ticket, _held), do: ""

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
    # testing/FR-1526: every runner of the queue admits on the seats the queue records.
    count = Tickets.locked(queue, fn -> Tickets.seats(queue, HeavyRun.named_runs()) end)
    Gatehouse.Config.put_scoped(:heavy_runs, count)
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
        mine =
          if decision == :local do
            queue
            |> mark(mine, "route", "local")
            |> then(&mark(queue, &1, "route_reason", "local (#{Process.get(:heavy_route_line)})"))
          else
            mine
          end

        admit_local(queue, tickets, mine)
    end
  end

  defp admit_local(queue, tickets, mine) do
    ceiling = Process.get(:heavy_ceiling) || Seat.ceiling()
    loads = Seat.loads()
    over = Seat.over(loads, ceiling) || Room.held(room_kind(mine))

    cond do
      no_room?(mine) ->
        :wait

      next(tickets)["id"] != mine["id"] ->
        unhead(queue, mine)
        :wait

      over != nil and rank(mine) < 2 ->
        take(
          queue,
          mine,
          "admitted over the ceiling as a #{mine["gate_class"]} run: " <>
            "load #{Seat.number(loads.five)}, ceiling #{Seat.number(ceiling)}; kept back by #{over}"
        )

      over != nil ->
        mine = mark(queue, mine, "waiting", over)

        case kept_back(queue, mine) do
          {:bound, kept} ->
            take(
              queue,
              mine,
              "admitted over the ceiling after #{kept} s: " <>
                "load #{Seat.number(loads.five)}, ceiling #{Seat.number(ceiling)}; kept back by #{over}"
            )

          :wait ->
            :wait
        end

      true ->
        take(queue, mine, nil)
    end
  end

  defp room_kind(ticket), do: if(Seat.ticket_kind(ticket) == "prepush", do: "heavy", else: "gate")

  # A busy seat names its holder in the ticket's `waiting` (`testing/FR-1414`) and how many
  # seats are held (`testing/FR-1526`),
  # a gate run that began to wait first its label (`testing/FR-1449`).
  defp take(queue, mine, note) do
    label = Tickets.label(mine)
    since = if rank(mine) == 2, do: mine["enqueued"]

    case HeavyRun.admit(label, since: since) do
      {:behind, behind} ->
        mark(queue, mine, "waiting", "behind #{behind}, which began to wait first")
        :wait

      {:ok, token, release} ->
        {:ok, admitted(queue, mine, note, %{}), token, release}

      {:busy, port} ->
        # A run the bound admits over the ceiling is no guest: a guest stays under it.
        case if(note, do: :none, else: HeavyRun.admit_guest(label)) do
          {:ok, token, release, holder} ->
            guest = %{"guest_of" => Map.take(holder, ["label", "pid"])}
            {:ok, admitted(queue, mine, note, guest), token, release}

          :none ->
            held = "#{HeavyRun.seats_held()} of #{HeavyRun.count()} seats held"
            mark(queue, mine, "waiting", "#{Records.held_by(port)}, #{held}")
            :wait
        end
    end
  end

  defp admitted(queue, mine, note, extra) do
    withdraw(queue, mine["id"])
    if note, do: IO.puts("heavy run #{mine["id"]}: #{note}")

    ticket =
      mine
      |> Map.merge(extra)
      |> Map.merge(%{"admitted" => System.os_time(:microsecond), "state" => "running"})
      |> Map.drop(["waiting", "no_room_until"])

    :ok = Tickets.write(queue, ticket)
    ticket
  end

  # The head the ceiling keeps back (`testing/FR-1408`): a wait on a busy seat
  # does not count, so the time starts once `HeavyRun.admit/1` would find a
  # seat. Aged at `starve_after_s`, which publishes the run; admitted at twice it.
  defp kept_back(queue, mine) do
    if HeavyRun.seat_free?() do
      now = System.os_time(:microsecond)
      mine = mark(queue, mine, "load_wait_since", mine["load_wait_since"] || now)
      kept = div(now - mine["load_wait_since"], 1_000_000)

      case starve_after(mine) do
        nil ->
          :wait

        starve when kept >= 2 * starve ->
          {:bound, kept}

        starve when kept >= starve ->
          publish(queue, mine)
          :wait

        _ ->
          withdraw(queue, mine["id"])
          :wait
      end
    else
      withdraw(queue, mine["id"])
      :wait
    end
  end

  defp unhead(queue, %{"load_wait_since" => since} = mine) when since != nil do
    withdraw(queue, mine["id"])
    :ok = Tickets.write(queue, Map.delete(mine, "load_wait_since"))
  end

  defp unhead(_queue, _mine), do: :ok

  # ⚠️ A ticket written before `starve_after_s` existed ages at the default.
  defp starve_after(ticket), do: Map.get(ticket, "starve_after_s", @starve_after_s)

  # The aged run's publication (`testing/FR-1408`), refreshed at most every
  # 15 s, for readers that load no project: `Queue.aged/1`, the gate slot pool
  # and `lagrange-lane-gate`. Times are Unix seconds.
  defp publish(queue, ticket) do
    now = System.monotonic_time(:millisecond)

    case Process.get(:heavy_aged_at) do
      at when is_integer(at) and now - at < @aged_refresh_ms ->
        :ok

      _ ->
        aged = %{
          "id" => ticket["id"],
          "load_wait_since" => div(ticket["load_wait_since"], 1_000_000),
          "refreshed" => System.os_time(:second)
        }

        Gatehouse.AtomicFile.write!(aged_path(queue), JSON.encode!(aged))
        Process.put(:heavy_aged_at, now)
        :ok
    end
  end

  defp withdraw(queue, id) do
    Process.delete(:heavy_aged_at)

    case read_aged(aged_path(queue)) do
      %{"id" => ^id} -> File.rm(aged_path(queue))
      _ -> :ok
    end

    :ok
  end

  defp aged_path(queue), do: Path.join(queue, "aged.json")

  defp read_aged(path) do
    with {:ok, text} <- File.read(path),
         {:ok, %{"id" => id, "load_wait_since" => since, "refreshed" => at} = aged}
         when is_binary(id) and is_integer(since) and is_integer(at) <- JSON.decode(text) do
      aged
    else
      _ -> nil
    end
  end

  @doc """
  The aged heavy run of a queue of this account (`testing/FR-1408`), from
  each `queue-*/aged.json` under `state_dir`: the longest waiting one
  refreshed within #{@aged_fresh_s} s, with `waited` its seconds kept back,
  else nil.
  """
  @spec aged(Path.t()) :: map() | nil
  def aged(state_dir \\ Records.state_dir()) do
    now = System.os_time(:second)

    Path.join(state_dir, "gatehouse/queue-*/aged.json")
    |> Path.wildcard()
    |> Enum.map(&read_aged/1)
    |> Enum.filter(&(&1 && now - &1["refreshed"] <= @aged_fresh_s))
    |> Enum.min_by(& &1["load_wait_since"], fn -> nil end)
    |> then(&(&1 && Map.put(&1, "waited", now - &1["load_wait_since"])))
  end

  # ⚠️ Under the queue lock.
  defp mark(queue, ticket, key, value) do
    if ticket[key] == value do
      ticket
    else
      ticket = Map.put(ticket, key, value)
      :ok = Tickets.write(queue, ticket)
      ticket
    end
  end

  defp routable?(tickets, mine) do
    tickets
    |> queued()
    |> Enum.take_while(&(&1["id"] != mine["id"]))
    |> Enum.all?(&(&1["route"] == "local"))
  end

  # ⚠️ Outside the queue lock, since it may ask other seats.
  defp route(queue, id) do
    tickets = Tickets.all(queue)
    mine = Enum.find(tickets, &(&1["id"] == id))
    root = mine && (mine["root"] || mine["cwd"])
    kind = mine && Seat.ticket_kind(mine)

    with %{"state" => "queued", "pulled" => nil} <- Map.put_new(mine || %{}, "pulled", nil),
         [_ | _] = seats <- remote_seats(root),
         gate when is_binary(gate) <- Remote.gate(kind),
         true <- (mine["route_after"] || 0) <= System.os_time(:second),
         true <- (mine["lost"] || 0) < 2,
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

  defp end_hook(%{"end_hook" => [executable | args]} = ticket, seat, code, log) do
    case System.find_executable(executable) do
      nil ->
        IO.puts("heavy run #{ticket["id"]}: no end hook named #{executable}")

      path ->
        {out, status} =
          System.cmd(path, args ++ [seat.name, Integer.to_string(code), log],
            stderr_to_stdout: true
          )

        if status != 0,
          do: IO.puts("heavy run #{ticket["id"]}: end hook exit #{status}: #{String.trim(out)}")
    end
  end

  defp end_hook(_ticket, _seat, _code, _log), do: :ok

  defp run_admitted(_queue, :gone), do: :ok

  defp run_admitted(queue, {:routed, ticket, seat}) do
    lost = ticket["lost"] || 0

    case Remote.run(ticket, seat) do
      # testing/FR-1616: a lost seat is asked once more, then the run overflows here.
      {:ran, @lost} when lost == 0 ->
        IO.puts(
          "heavy run #{ticket["id"]}: #{seat.name} lost the connection; asking it once more"
        )

        run_admitted(queue, {:routed, Map.put(ticket, "lost", 1), seat})

      {:ran, @lost} ->
        here(queue, ticket, seat, "lost the connection twice; overflow, it runs here", 2)

      {:ran, code} ->
        # Before the ticket ends, so a waiter finds what the hook writes.
        end_hook(ticket, seat, code, Tickets.log_path(queue, ticket["id"]))

        Tickets.locked(queue, fn ->
          ended = %{"exit" => code, "ended" => System.os_time(:microsecond), "state" => "ended"}
          Tickets.write(queue, queue |> Tickets.read(ticket["id"]) |> Map.merge(ended))
        end)

      {:refused, reason} ->
        here(queue, ticket, seat, reason <> "; overflow, it waits for a seat here", lost)
    end
  end

  defp run_admitted(queue, {:ok, ticket, token, release}) do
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

    case Tickets.no_room(queue, ticket["id"]) do
      reason when is_binary(reason) and extra == %{} ->
        give_back(queue, ticket["id"], reason)
        release.()
        run_admitted(queue, wait_seat(queue, ticket["id"]))

      _ ->
        finish(queue, ticket, {code, extra}, started, load_max)
        release.()
    end
  end

  # The command had no room of its own: the run waits in the queue, never on its seat (`deployment/FR-361`).
  defp give_back(queue, id, reason) do
    Tickets.locked(queue, fn ->
      back = %{
        "state" => "queued",
        "waiting" => reason,
        "no_room_until" => System.os_time(:second) + @no_room_s
      }

      ticket = queue |> Tickets.read(id) |> Map.merge(back) |> Map.drop(["admitted", "guest_of"])
      :ok = Tickets.write(queue, ticket)
    end)
  end

  defp finish(queue, ticket, {code, extra}, started, load_max) do
    waited = div(ticket["admitted"] - ticket["enqueued"], 1000)
    if ticket["root"], do: HeavyRun.record_wait(ticket["root"], Tickets.label(ticket), waited)
    seconds = (System.monotonic_time(:millisecond) - started) / 1000
    ended = Map.merge(extra, %{"exit" => code, "ended" => System.os_time(:microsecond)})

    final =
      Tickets.locked(queue, fn ->
        project = Seat.project(ticket["root"] || ticket["cwd"] || File.cwd!())
        Seat.record(Seat.ticket_kind(ticket), seconds, code, load_max, project)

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
  end

  defp here(queue, ticket, seat, reason, lost) do
    IO.puts("heavy run #{ticket["id"]}: #{seat.name} #{reason}")

    Tickets.locked(queue, fn ->
      back = %{
        "state" => "queued",
        "route" => "local",
        "route_reason" => "#{seat.name} #{reason}",
        "route_after" => System.os_time(:second) + @refused_s,
        "lost" => lost
      }

      Tickets.write(
        queue,
        queue |> Tickets.read(ticket["id"]) |> Map.merge(back) |> Map.delete("seat")
      )
    end)

    Process.delete(:heavy_route)
    run_admitted(queue, wait_seat(queue, ticket["id"]))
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

  # ⚠️ Under the queue lock. A second runner of a ticket finds the first's pid when it
  # claims, and leaves.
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
            abandon(queue, ticket, now)
        end
      end

    stalled = if boot?, do: queued(tickets), else: List.wrap(next(tickets))
    drop_aged(queue, tickets)

    for ticket <- stalled,
        boot? or not starting?(ticket, now),
        not Tickets.alive?(ticket),
        do: Runner.launch(queue, ticket)

    Tickets.all(queue)
  end

  # A publication whose run is no longer queued with a live runner goes
  # (`testing/FR-1408`): a run admitted, cancelled or left by its runner.
  defp drop_aged(queue, tickets) do
    with %{"id" => id} <- read_aged(aged_path(queue)),
         ticket = Enum.find(tickets, &(&1["id"] == id)),
         false <- match?(%{"state" => "queued"}, ticket) and Tickets.alive?(ticket) do
      File.rm(aged_path(queue))
    end

    :ok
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

  @doc """
  When the head of this machine's queue was enqueued, in Unix microseconds:
  its oldest admissible queued run with a live runner, nil when there is none.
  A gate run that began to wait later waits for it (`testing/FR-1449`).
  """
  @spec head_enqueued() :: integer() | nil
  def head_enqueued do
    case next(Tickets.all(dir())) do
      %{"enqueued" => at} = ticket when is_integer(at) -> if Tickets.alive?(ticket), do: at
      _ -> nil
    end
  end

  # The queued tickets in admission order: hotfix tickets first (`testing/FR-1499`), then re-proofs
  # (`testing/FR-1299`), each group oldest first. Once two re-proofs in a row were admitted while a
  # whole run waited, the rest go oldest first, so that run is next.
  defp queued(tickets) do
    waiting = Enum.filter(tickets, &(&1["state"] == "queued"))
    first? = streak(tickets, waiting) < @reproof_streak
    Enum.sort_by(waiting, &{&1["hotfix"] != true, first? and not reproof?(&1)})
  end

  defp reproof?(ticket), do: ticket["class"] == "reproof"

  # The re-proofs admitted since the oldest waiting whole run was enqueued and no whole run was admitted.
  defp streak(tickets, waiting) do
    case Enum.find(waiting, &(not reproof?(&1))) do
      nil ->
        0

      whole ->
        since =
          for(t <- tickets, not reproof?(t), is_integer(t["admitted"]), do: t["admitted"])
          |> Enum.max(fn -> 0 end)
          |> max(whole["enqueued"] || 0)

        Enum.count(
          tickets,
          &(reproof?(&1) and is_integer(&1["admitted"]) and &1["admitted"] > since)
        )
    end
  end

  # The oldest queued ticket of the first class whose `after` run has ended, is lost or is gone. A run whose command
  # found no room is passed over until it is asked again, and so is each later run of that command, so the first keeps
  # its place for the room (`deployment/FR-361`).
  defp next(tickets) do
    states = Map.new(tickets, &{&1["id"], &1["state"]})

    tickets
    |> queued()
    |> Enum.filter(&(states[&1["after"]] not in ["queued", "running"]))
    |> Enum.sort_by(&rank/1)
    |> first_with_room([])
  end

  defp first_with_room([], _full), do: nil

  defp first_with_room([ticket | rest], full) do
    command = List.first(ticket["command"] || [])

    cond do
      no_room?(ticket) -> first_with_room(rest, [command | full])
      command in full -> first_with_room(rest, full)
      true -> ticket
    end
  end

  defp no_room?(ticket), do: (ticket["no_room_until"] || 0) > System.os_time(:second)

  defp rank(%{"gate_class" => "main"}), do: 0
  defp rank(%{"gate_class" => "land"}), do: 1
  defp rank(_ticket), do: 2

  defp now_ms, do: System.monotonic_time(:millisecond)
end
