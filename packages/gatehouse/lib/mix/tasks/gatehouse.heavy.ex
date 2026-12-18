defmodule Mix.Tasks.Gatehouse.Heavy do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Queues a heavy run, waits on one or lists the queue"
  @moduledoc """
  The door to the machine's heavy-run queue (`Gatehouse.HeavyRun.Queue`,
  `testing/FR-1239` to `testing/FR-1241`, `deployment/FR-386`).

      mix gatehouse.heavy enqueue [--after ID] [--timeout MIN] [--supersede] [--branch B --sha S [--repo DIR]] [--kind KIND] [--end-hook CMD] -- mix prepush
      mix gatehouse.heavy wait ID [--deadline MIN]
      mix gatehouse.heavy cancel ID [--note TEXT]
      mix gatehouse.heavy status | boot
      mix gatehouse.heavy seat [--json] [--install]
      mix gatehouse.heavy room [--running N] [--kind KIND] [--json]
      mix gatehouse.heavy claim ID --by SEAT | renew ID --by SEAT | settle ID --by SEAT --exit N < LOG
      mix gatehouse.heavy pull
      mix gatehouse.heavy -- molecule test -s push_deploy

  `enqueue` prints the run's id; runs start in enqueue order as seats free, one
  with `--after` once that run ended, its `--timeout` counted from the start.
  With `--branch` and `--sha` a run supersedes each queued run of that branch
  but `main` whose sha is an ancestor of `S` in the repository `DIR`. `--kind`
  names the run's gate kind, so a seat that runs it can take it; a routed run
  that names `--sha` and `--repo` goes as that commit of `DIR`, and once it
  ended `CMD` runs with the seat's name, the exit and the log's path
  (`testing/FR-1524`). `wait`
  exits with the run's status after its log's last 40 lines: 75 for a lost
  run, 130 for a superseded one, 124 at the deadline. `cancel` ends a queued
  run with exit 130 and the note in its log (`deployment/FR-393`), stops a
  running one, its command and every process it started, frees its seat and
  returns once it ended with exit 130, its log naming the cancel and the note
  (`testing/FR-1324`, `testing/FR-1354`); it refuses, exit 2, an ended or
  lost run. Stop your own run this way, by the id `enqueue` printed, never
  with `pkill` or `killall` by name, which ends other sessions' runs too. An
  enqueuer on other pins than `mise.toml` is refused with exit 75 and takes no
  ticket, and a run starts under `mise exec --` where `mise` is on the PATH
  (`testing/FR-1353`). `boot` is a host's start pass. `--supersede` first
  cancels each queued or running run of the same command in the same worktree
  or on the same branch but `main` (`testing/FR-1325`). A bare command is
  `enqueue` then `wait`; inside a heavy run it runs.

  `--hotfix` marks the ticket: it is admitted before any ticket that is not one
  (`testing/FR-1499`).
  `--class reproof` marks a re-proof: queued, it goes before every ticket that
  is not one, but no more than two in a row while such a ticket waits
  (`testing/FR-1299`); `status` shows each ticket's class.

  `seat` prints this seat's report (`testing/FR-1346`) and takes nothing;
  `--install` writes the `launchd` agent that runs `pull` every 120 s.
  `room` says whether new work may start here (`testing/FR-1433`): it compares
  the five-minute load with the seat's ceiling as every gate does, then asks
  `Gatehouse.HeavyRun.Room` for a start of `--kind` (`turn`, `lane`, `gate`, `heavy`;
  default `turn`, `testing/FR-9330`), prints
  `room: ...` and exits 0, or with N (default 1) pieces of work running and
  the load at the ceiling prints `held: load L over ceiling C (one minute O)`
  and exits 75; `--json` prints the figures. It takes and writes nothing.
  `claim`, `renew` and `settle` act for another seat on a queued, claimed
  and claimed run (`deployment/FR-422`) and refuse any other with exit 2
  naming its state; `pull` runs one pull pass (`testing/FR-1350`).
  """
  use Mix.Task

  alias Gatehouse.HeavyRun
  alias Gatehouse.HeavyRun.{Pull, Queue, RawIO, Room, Seat}

  @usage "usage: mix gatehouse.heavy enqueue [--after ID] [--timeout MIN] " <>
           "[--supersede] [--hotfix] [--class reproof] [--branch B --sha S [--repo DIR]] [--kind KIND] [--end-hook CMD] -- COMMAND [ARGS] | " <>
           "wait ID [--deadline MIN] | cancel ID [--note TEXT] | status | boot | seat [--json] [--install] | " <>
           "room [--running N] [--kind KIND] [--json] | " <>
           "claim ID --by SEAT | renew ID --by SEAT | settle ID --by SEAT --exit N | pull | -- COMMAND [ARGS]"

  @impl Mix.Task
  def run(["enqueue" | args]) do
    {flags, command} = split(args)
    Gatehouse.PrepushGrant.refuse_command!(command)

    {opts, _, _} =
      OptionParser.parse(flags,
        strict: [
          after: :string,
          timeout: :float,
          branch: :string,
          sha: :string,
          repo: :string,
          supersede: :boolean,
          hotfix: :boolean,
          class: :string,
          kind: :string,
          end_hook: :string
        ]
      )

    ticket = [after: opts[:after], timeout_ms: ms(opts[:timeout]), root: root()]

    ticket =
      ticket ++ Keyword.take(opts, [:branch, :sha, :repo, :supersede, :hotfix, :kind, :class])

    ticket =
      if opts[:end_hook],
        do: ticket ++ [end_hook: OptionParser.split(opts[:end_hook])],
        else: ticket

    case Queue.enqueue(command, ticket) do
      {:ok, id} -> IO.puts(id)
      refused -> finish(refused)
    end
  end

  def run(["wait", id | args]) do
    {opts, _, _} = OptionParser.parse(args, strict: [deadline: :float])
    finish(Queue.wait(id, deadline_ms: ms(opts[:deadline])))
  end

  def run(["cancel", id | args]) do
    {opts, _, _} = OptionParser.parse(args, strict: [note: :string])

    case Queue.cancel(id, note: opts[:note]) do
      :ok ->
        IO.puts("cancelled #{id}")

      {:error, message} ->
        IO.puts(:stderr, "mix gatehouse.heavy: #{message}")
        exit({:shutdown, 2})
    end
  end

  def run(["status"]) do
    IO.puts(Queue.status())
    IO.puts(Gatehouse.Budget.Schedulers.census_line())
  end

  def run(["seat" | args]) do
    {opts, _, _} = OptionParser.parse(args, strict: [json: :boolean, install: :boolean])

    cond do
      opts[:install] ->
        case Pull.install(root()) do
          :ok -> IO.puts("heavy pull agent installed")
          {:error, message} -> Mix.raise("mix gatehouse.heavy: #{message}")
        end

      opts[:json] ->
        IO.puts(JSON.encode!(Seat.report(root())))

      true ->
        IO.puts(Seat.text(Seat.report(root())))
    end
  end

  def run(["room" | args]) do
    {opts, _, _} =
      OptionParser.parse(args, strict: [running: :integer, json: :boolean, kind: :string])

    running = max(opts[:running] || 1, 0)
    loads = Seat.loads()
    ceiling = Seat.ceiling(root())
    kind = opts[:kind] || "turn"

    Map.has_key?(Room.costs(), kind) ||
      Mix.raise(
        "mix gatehouse.heavy room: --kind is one of #{Enum.join(Map.keys(Room.costs()), ", ")}"
      )

    reason = if running > 0, do: Seat.over(loads, ceiling) || Room.held(kind)

    if opts[:json] do
      %{
        room: reason == nil,
        reason: reason,
        five: loads.five,
        one: loads.one,
        ceiling: ceiling,
        cpus: Seat.cpus(),
        running: running
      }
      |> JSON.encode!()
      |> IO.puts()
    else
      IO.puts(room_line(running, loads, ceiling, reason))
    end

    if reason, do: exit({:shutdown, 75})
  end

  def run(["claim", id | args]), do: for_seat(args, &Queue.claim(id, &1))
  def run(["renew", id | args]), do: for_seat(args, &Queue.renew(id, &1))

  def run(["settle", id | args]) do
    {opts, _, _} = OptionParser.parse(args, strict: [by: :string, exit: :integer])
    code = opts[:exit] || Mix.raise(@usage)
    for_seat(args, &Queue.settle(id, &1, code, RawIO.read() |> text()))
  end

  def run(["pull"]) do
    for {id, code} <- Pull.pass(root()), do: IO.puts("pulled #{id}: exit #{code}")
    :ok
  end

  def run(["boot"]), do: Queue.boot()
  def run(["--hotfix", "--" | command]), do: run_command(command, hotfix: true)
  def run(["--" | command]), do: run_command(command)
  def run([]), do: Mix.raise(@usage)
  def run(command), do: run_command(command)

  defp run_command(command, enqueue \\ [])

  defp run_command([], _enqueue), do: Mix.raise(@usage)

  defp run_command([executable | args] = command, enqueue) do
    Gatehouse.PrepushGrant.refuse_command!(command)

    if HeavyRun.inside?() do
      path =
        System.find_executable(executable) ||
          Mix.raise("mix gatehouse.heavy: no executable named #{executable}")

      {_output, status} =
        System.cmd(path, args, into: IO.stream(:stdio, :line), stderr_to_stdout: true)

      if status != 0, do: exit({:shutdown, status})
    else
      case Queue.enqueue(command, [root: root()] ++ enqueue) do
        {:ok, id} ->
          IO.puts(:stderr, "heavy run #{id}: queued")
          finish(Queue.wait(id, follow: true))

        refused ->
          finish(refused)
      end
    end
  end

  defp for_seat(args, fun) do
    {opts, _, _} = OptionParser.parse(args, strict: [by: :string, exit: :integer])
    by = opts[:by] || Mix.raise(@usage)

    case fun.(by) do
      {:ok, ticket} ->
        IO.puts(JSON.encode!(ticket))

      {:error, message} ->
        IO.puts(:stderr, "mix gatehouse.heavy: #{message}")
        exit({:shutdown, Queue.state_exit()})
    end
  end

  # testing/FR-1433: whether one more piece of work may start here, on the reading every gate admits by.
  defp room_line(0, _loads, _ceiling, nil), do: "room: nothing running"

  defp room_line(_running, %{five: nil}, _ceiling, nil),
    do: "room: the load could not be read, so nothing holds"

  defp room_line(_running, %{five: five}, ceiling, nil),
    do: "room: load #{Seat.number(five)} under ceiling #{Seat.number(ceiling)}"

  defp room_line(_running, %{one: one}, _ceiling, reason) do
    if reason =~ "(one minute" or not is_number(one) or not String.starts_with?(reason, "load "),
      do: "held: " <> reason,
      else: "held: #{reason} (one minute #{Seat.number(one)})"
  end

  defp text(data) when is_binary(data), do: data
  defp text(_eof), do: ""

  defp finish({:ok, 0}), do: :ok
  defp finish({:ok, status}), do: exit({:shutdown, status})
  # A refusal over the environment exits 75, as the gate's preflight does (`testing/FR-1353`).
  defp finish({:error, {:environment, text}}) do
    IO.puts(:stderr, text)
    exit({:shutdown, 75})
  end

  defp finish({:error, message}), do: Mix.raise("mix gatehouse.heavy: #{message}")

  defp split(args) do
    case Enum.split_while(args, &(&1 != "--")) do
      {flags, ["--" | command]} -> {flags, command}
      {_flags, []} -> Mix.raise(@usage)
    end
  end

  defp ms(nil), do: nil
  defp ms(minutes), do: round(minutes * 60_000)

  defp root, do: Gatehouse.Config.root()
end
