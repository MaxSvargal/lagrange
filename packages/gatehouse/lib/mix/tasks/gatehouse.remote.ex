defmodule Mix.Tasks.Gatehouse.Remote do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a gate on a remote seat, attached or detached, and asks a detached run"
  @moduledoc """
  A gate run on a remote seat that outlives this end's connection
  (`testing/FR-1446`, `deployment/FR-482`, `deployment/FR-483`).

      mix gatehouse.remote GATE [REF] [--seat NAME] [--detach] [--wait] [--hotfix] [--files PATH,...]
      mix gatehouse.remote attach ID [--seat NAME]
      mix gatehouse.remote status ID [--seat NAME]
      mix gatehouse.remote cancel ID [--seat NAME]

  GATE is `precommit`, `prepush` or `step:NAME`; REF defaults to the clean
  HEAD, else the working tree. The seat is one of
  `Gatehouse.HeavyRun.Remote.seats/1`, the first when none is named. An
  attach or status that reads an ended run records its verdict on its tree.

  An attach whose connection drops reconnects, after 1 s and twice as long
  each time up to 30 s, for up to ten minutes since the connection was last
  up, printing only the log it has not printed yet; it exits with the run's
  exit code, 69 when the seat holds no such run or names it lost, and 255
  once ten minutes passed without a connection (`testing/FR-1502`). `cancel`
  stops the run and every process of its heavy run, removes its ticket and
  frees its seat, and exits with the seat's answer.

  Once a seat has started a detached run, the earlier detached run this
  repository started there for the same gate and branch (REF, else the
  checkout's branch) is cancelled as superseded (`testing/FR-1506`).

  A run the seat refused exits with the seat's status after the line
  `gatehouse.remote: SEAT refused the run (exit N: ...)`, any other refusal
  with 1 (`coding-loop/FR-1503`).

  `--hotfix` marks the host's heavy ticket, admitted first (`testing/FR-1499`).
  `--files PATH,...` runs a `step:NAME` on those paths, and `GATEHOUSE_KEEP_GOING=1`
  sends `--keep-going` with the gate (`testing/FR-1835`).

  `--wait` sends the run through `Gatehouse.HeavyRun.Remote.submit/4`
  (`testing/FR-1457`): to the named seat, else to every seat of
  `Remote.ci_seats/1` in order, waiting out a busy one within the `ci:`
  bound. It exits with the gate's status, and 75 after naming each seat's
  reason when no seat started the run.
  """

  use Mix.Task

  alias Gatehouse.HeavyRun.Remote

  @lost 255
  @busy 75
  @gone 69
  @first_retry_ms 1_000
  @max_retry_ms 30_000
  @window_ms 600_000

  @impl Mix.Task
  def run(args) do
    {opts, rest} =
      OptionParser.parse!(args,
        strict: [
          seat: :string,
          detach: :boolean,
          wait: :boolean,
          hotfix: :boolean,
          files: :string
        ]
      )

    root = Gatehouse.Config.root()

    case rest do
      [verb, id] when verb in ["attach", "status", "cancel"] ->
        ask(seat(root, opts[:seat]), root, verb, id)

      [gate | ref] when length(ref) <= 1 ->
        if opts[:wait],
          do: wait(root, gate, List.first(ref), opts),
          else: start(seat(root, opts[:seat]), root, gate, List.first(ref), opts)

      _ ->
        usage()
    end
  end

  defp start(seat, root, gate, ref, opts) do
    case Remote.start(seat, root, gate,
           ref: ref,
           detach: opts[:detach],
           hotfix: opts[:hotfix],
           files: files(opts)
         ) do
      {:detached, id} ->
        detached(seat, root, gate, ref, id)

      {:ran, status} ->
        done(status)

      {:refused, reason} ->
        Mix.shell().error("gatehouse.remote: #{seat.name} #{reason}")
        exit({:shutdown, refused_status(reason)})
    end
  end

  defp files(opts), do: String.split(opts[:files] || "", ",", trim: true)

  # coding-loop/FR-1503: a seat's refusal keeps the seat's exit status.
  defp refused_status(reason) do
    case Regex.run(~r/^refused the run \(exit (\d+)/, reason) do
      [_, status] when status != "0" -> String.to_integer(status)
      _ -> 1
    end
  end

  defp wait(root, gate, ref, opts) do
    seats = if opts[:seat], do: [seat(root, opts[:seat])], else: Remote.ci_seats(root)

    if seats == [] do
      Mix.shell().error("gatehouse.remote: no remote seat is configured")
      exit({:shutdown, 2})
    end

    case Remote.submit(seats, root, gate,
           ref: ref,
           detach: opts[:detach],
           hotfix: opts[:hotfix],
           files: files(opts)
         ) do
      {:detached, id, seat} ->
        detached(seat, root, gate, ref, id)

      {:ran, status, _seat} ->
        done(status)

      {:unavailable, reasons} ->
        Mix.shell().error(
          "gatehouse.remote: no seat started the run: " <> Enum.join(reasons, "; ")
        )

        exit({:shutdown, @busy})
    end
  end

  defp detached(seat, root, gate, ref, id) do
    IO.puts(
      "gatehouse.remote: run #{id} on #{seat.name} goes on; attach with: #{attach(id, seat)}"
    )

    with branch when is_binary(branch) <- ref || branch(root),
         {:ok, file} <- runs_file(root) do
      key = [seat.name, gate, branch]
      {earlier, others} = Enum.split_with(read_runs(file), &match?({^key, _}, &1))

      for {_key, run} <- earlier, run != id, do: supersede(seat, run, id)

      File.mkdir_p!(Path.dirname(file))

      File.write!(
        file,
        for({k, run} <- [{key, id} | others], do: Enum.join(k ++ [run], "\t") <> "\n")
      )
    end
  end

  defp supersede(seat, earlier, id) do
    case Remote.follow(seat, ["cancel", earlier], nil) do
      {0, _lines} ->
        IO.puts("gatehouse.remote: run #{earlier} on #{seat.name} is superseded by #{id}")

      {status, _lines} ->
        Mix.shell().error(
          "gatehouse.remote: could not cancel run #{earlier} on #{seat.name}, superseded by #{id} (exit #{status})"
        )
    end
  end

  defp branch(root) do
    case System.cmd("git", ~w(symbolic-ref --short -q HEAD), cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp runs_file(root) do
    case System.cmd("git", ~w(rev-parse --path-format=absolute --git-common-dir),
           cd: root,
           stderr_to_stdout: true
         ) do
      {dir, 0} -> {:ok, Path.join([String.trim(dir), "gatehouse", "remote_detached.tsv"])}
      _ -> :error
    end
  end

  defp read_runs(file) do
    case File.read(file) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [s, g, b, run] <- [String.split(line, "\t")],
            do: {[s, g, b], run}

      {:error, _} ->
        []
    end
  end

  defp ask(seat, root, "attach", id), do: attach(seat, root, id, 0, nil, @first_retry_ms)

  defp ask(seat, _root, "cancel", id) do
    {status, _lines} = Remote.follow(seat, ["cancel", id], nil)
    done(status)
  end

  defp ask(seat, root, verb, id) do
    {status, lines} = Remote.follow(seat, [verb, id], nil)
    Remote.settle(seat, root, lines)
    done(status)
  end

  # `seen` counts the run's log lines printed so far; `dropped` is when the
  # connection was last up, nil before the first drop.
  defp attach(seat, root, id, seen, dropped, retry_ms) do
    {status, lines} = Remote.follow(seat, ["attach", id], nil, seen)
    seen = max(seen, Enum.count(lines, &(not Remote.state_line?(&1))))

    case {state(lines, id), status} do
      {"exit " <> code, _status} ->
        Remote.settle(seat, root, lines)
        done(String.to_integer(code))

      {"lost", _status} ->
        gone(seat, id)

      {nil, 2} ->
        if Enum.any?(lines, &String.contains?(&1, "no run #{id} of ")),
          do: gone(seat, id),
          else: done(2)

      {_state, @lost} ->
        now = System.monotonic_time(:millisecond)

        {dropped, retry_ms} =
          if lines == [] and dropped, do: {dropped, retry_ms}, else: {now, @first_retry_ms}

        reconnect(seat, root, id, seen, dropped, retry_ms, window_ms() - (now - dropped))

      {_state, status} ->
        Remote.settle(seat, root, lines)
        done(status)
    end
  end

  defp reconnect(seat, _root, id, _seen, _dropped, _retry_ms, left) when left <= 0 do
    IO.puts(
      "gatehouse.remote: lost the connection to #{seat.name}; run #{id} goes on, " <>
        "attach again with: #{attach(id, seat)}"
    )

    exit({:shutdown, @lost})
  end

  defp reconnect(seat, root, id, seen, dropped, retry_ms, left) do
    wait = min(retry_ms, left)

    IO.puts(
      "gatehouse.remote: lost the connection to #{seat.name}; " <>
        "reconnecting to run #{id} in #{Float.round(wait / 1000, 1)} s"
    )

    Process.sleep(wait)
    attach(seat, root, id, seen, dropped, min(retry_ms * 2, @max_retry_ms))
  end

  defp state(lines, id) do
    Enum.find_value(Enum.reverse(lines), fn line ->
      case Regex.run(
             ~r/^lane-gate: run #{Regex.escape(id)} of \S+, gate \S+, tree \S+, (.+)$/,
             line
           ) do
        [_, state] -> state
        _ -> nil
      end
    end)
  end

  defp gone(seat, id) do
    Mix.shell().error("gatehouse.remote: #{seat.name} holds no live run #{id}; it is lost")
    exit({:shutdown, @gone})
  end

  defp window_ms, do: Gatehouse.Config.override(:attach_window_ms) || @window_ms

  defp attach(id, seat), do: "mix gatehouse.remote attach #{id} --seat #{seat.name}"

  defp done(0), do: :ok
  defp done(status), do: exit({:shutdown, status})

  defp seat(root, name) do
    seats = Enum.uniq_by(Remote.seats(root) ++ Remote.ci_seats(root), & &1.name)

    case Enum.find(seats, &(name == nil or &1.name == name)) do
      nil ->
        Mix.shell().error("gatehouse.remote: no remote seat #{name || "is configured"}")
        exit({:shutdown, 2})

      seat ->
        seat
    end
  end

  defp usage do
    Mix.shell().error(
      "usage: mix gatehouse.remote GATE [REF] [--seat NAME] [--detach] [--wait] [--hotfix] [--files PATH,...] | attach ID | status ID | cancel ID"
    )

    exit({:shutdown, 2})
  end
end
