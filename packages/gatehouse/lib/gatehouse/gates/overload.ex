defmodule Gatehouse.Gates.Overload do
  @moduledoc """
  The overload rerun (`testing/FR-1349`, design D7). A gate samples the
  one-minute load while it runs; each step's result gets the highest load
  over its own span and the seat's ceiling in its `stats`, so its
  `gate_step` event carries both. A step that ended failed at a highest load
  at or over the ceiling runs once more, alone, through `mix gatehouse.step
  NAME --all` on the same tree, on the seat with the lowest load per ceiling
  among the seats under their ceiling, this seat included. A green rerun is
  `%Result{status: :environment, kind: :overload}`, which the verdict counts
  as passed and the report still names, and the steps it held back run then;
  a red rerun is failed with both outputs. The reruns of one `apply/4` share one wait of 10 minutes
  (`GATEHOUSE_OVERLOAD_WAIT_MS`) for a seat under its ceiling; past it each
  overload red fails naming each seat's load (`testing/FR-1379`). A rerun on
  another seat gives up this seat while it runs there
  (`Gatehouse.HeavyRun.away/2`, `testing/FR-1448`).
  A failed step whose failures are all timeouts, at a highest load over the core
  budget (`GATEHOUSE_BUDGET_CORES`, else the seat's CPUs), reruns once the same way
  (`testing/FR-1479`): a green rerun is `kind: :load_red`, which passes the gate; a
  rerun failing with timeouts alone again is `kind: :load_red_again`, which ends the
  gate with the verdict `load-red`.
  A red of a step whose `Gatehouse.Step.load/1` is `:steady` is no overload
  red: it fails at once, its load named (`testing/FR-1378`).

  A remote rerun of a light gate's step (`precommit`, `testing/FR-1476`)
  asks the entry for `precommit-step:NAME`, which runs beside the light runs
  and in no heavy queue; a heavy gate's asks for `step:NAME`. A seat that
  refuses the rerun (one whose entry predates the light kind among them)
  is named and leaves it to another seat under its ceiling, this one
  included (`testing/FR-1450`).

  A red whose rerun, as long as its first run, cannot end before
  `GATEHOUSE_RERUNS_UNTIL` (the time lane-gate leaves for reruns,
  `deployment/FR-1679`) is not rerun: it stays failed with a line saying so,
  so the gate ends on the step's red, not on its wall stop
  (`testing/FR-1422/S4`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.{Remote, Seat}
  alias Gatehouse.HeavyRun.Seat.Sampler
  alias Gatehouse.{Result, Step}

  @wait_ms 600_000
  @poll_ms 15_000
  @quiet_ms 600_000

  @type t :: %{
          sampler: pid(),
          loads: pid(),
          ceiling: float(),
          seat: String.t(),
          gate: atom() | nil
        }

  @doc "Starts the sampler and the per-step load table of one run of `gate` in `root`."
  @spec start(Path.t(), atom() | nil) :: t()
  def start(root, gate \\ nil) do
    {:ok, loads} = Agent.start_link(fn -> %{} end)

    %{
      sampler: Sampler.start(),
      loads: loads,
      ceiling: Seat.ceiling(root),
      seat: Seat.name(root),
      gate: gate
    }
  end

  @doc "Stops what `start/1` started."
  @spec stop(t()) :: :ok
  def stop(state) do
    Sampler.stop(state.sampler)
    Agent.stop(state.loads)
  end

  @doc """
  `on_result` with each result's highest load (over its `seconds`, ending
  now) noted before it is called.
  """
  @spec watch(t(), (Result.t() -> term())) :: (Result.t() -> term())
  def watch(state, on_result) do
    fn result ->
      since = System.monotonic_time(:millisecond) - round((result.seconds || 0) * 1000)
      load = Sampler.max_since(state.sampler, since)
      Agent.update(state.loads, &Map.put(&1, result.step.name, load))
      on_result.(result)
    end
  end

  @doc "Whether the seat's highest load since `since` (monotonic ms) reached its ceiling (`testing/FR-12211`)."
  @spec busy?(t(), integer()) :: boolean()
  def busy?(state, since) do
    load = Sampler.max_since(state.sampler, since)
    is_number(load) and load >= state.ceiling
  end

  @doc """
  The results with their loads in `stats` and each overload red rerun once;
  `rerun` runs one (the default `rerun/3`). The first rerun fixes the
  deadline every later one picks against; once a rerun found no seat by it,
  each later overload red fails at once with that rerun's readings.
  """
  @spec apply([Result.t()], t(), Path.t(), keyword()) :: [Result.t()]
  def apply(results, state, root, opts \\ []) do
    loads = Agent.get(state.loads, & &1)
    rerun = Keyword.get(opts, :rerun, &rerun/3)

    {results, _wait} =
      Enum.map_reduce(results, %{deadline: nil, none: nil}, fn result, wait ->
        load = loads[result.step.name]
        result = with_load(result, load, state.ceiling)

        cond do
          overload?(result, load, state.ceiling) ->
            first = %{seat: state.seat, load: load, ceiling: state.ceiling, gate: state.gate}
            redo(result, first, root, rerun, wait)

          load_red?(result, load) ->
            first = %{
              seat: state.seat,
              load: load,
              ceiling: state.ceiling,
              gate: state.gate,
              kind: :load_red,
              budget: budget(),
              timeouts: timeout_count(result.message)
            }

            redo(result, first, root, rerun, wait)

          over_ceiling?(result, load, state.ceiling) and proven(result) != [] ->
            {not_rerun(result, load, state, "#{Enum.join(proven(result), ", ")} failed alone"),
             wait}

          over_ceiling?(result, load, state.ceiling) ->
            {not_rerun(result, load, state, "load-steady"), wait}

          true ->
            {result, wait}
        end
      end)

    results
  end

  defp redo(result, _first, _root, _rerun, %{none: readings} = wait) when is_binary(readings),
    do: {no_seat(result, readings), wait}

  defp redo(result, first, root, rerun, wait) do
    case too_late(result, reruns_until()) do
      nil -> rerun_by_deadline(result, first, root, rerun, wait)
      late -> {%{result | message: join(result.message, late)}, wait}
    end
  end

  defp too_late(_result, nil), do: nil

  defp too_late(result, until) do
    seconds = round(result.seconds || 0)

    if System.os_time(:second) + seconds > until,
      do:
        "==> #{result.step.name}: not rerun: a rerun of #{seconds} s cannot end before the rerun " <>
          "time GATEHOUSE_RERUNS_UNTIL (#{until}); the red stands"
  end

  defp reruns_until,
    do: Gatehouse.Tests.Lanes.reruns_until(Gatehouse.Config.env("GATEHOUSE_RERUNS_UNTIL"))

  defp rerun_by_deadline(result, first, root, rerun, wait) do
    deadline = wait.deadline || deadline()

    case rerun.(result, Map.put(first, :deadline, deadline), root) do
      {:none, result, readings} ->
        waited = (System.monotonic_time(:millisecond) - deadline + wait_ms()) / 60_000

        Mix.shell().info(
          "==> waited #{Float.round(waited, 1)} minutes for a seat under its ceiling; every later overload red fails at once"
        )

        {result, %{wait | deadline: deadline, none: readings}}

      result ->
        {result, %{wait | deadline: deadline}}
    end
  end

  defp no_seat(result, readings),
    do: %{
      result
      | message:
          join(
            result.message,
            "no seat came under its ceiling within #{div(wait_ms(), 60_000)} minutes for the rerun: #{readings}"
          )
    }

  defp not_rerun(result, load, state, "load-steady"),
    do: failed_over(result, load, state, "load-steady, not rerun")

  defp not_rerun(result, load, state, why),
    do: failed_over(result, load, state, "not rerun: #{why}")

  defp failed_over(result, load, state, text),
    do: %{
      result
      | message:
          join(
            result.message,
            "#{result.step.name}: failed at load #{Seat.number(load)} over ceiling #{Seat.number(state.ceiling)} on #{state.seat}; #{text}"
          )
    }

  defp proven(%Result{stats: %{"fails_alone" => [_ | _] = tests}}), do: tests
  defp proven(_result), do: []

  defp not_passed(%Result{step: %Step{suites: true}, stats: %{"not_passed" => [_ | _] = files}}),
    do: files

  defp not_passed(_result), do: nil

  defp with_load(result, nil, _ceiling), do: result

  defp with_load(result, load, ceiling),
    do: %{
      result
      | stats: Map.merge(result.stats || %{}, %{"load_max" => load, "ceiling" => ceiling})
    }

  defp overload?(result, load, ceiling),
    do:
      over_ceiling?(result, load, ceiling) and Step.load(result.step) == :sensitive and
        proven(result) == []

  defp over_ceiling?(%Result{status: :failed}, load, ceiling) when is_number(load),
    do: load >= ceiling

  defp over_ceiling?(_result, _load, _ceiling), do: false

  defp load_red?(%Result{status: :failed} = result, load) when is_number(load),
    do: load > budget() and proven(result) == [] and timeout_count(result.message) > 0

  defp load_red?(_result, _load), do: false

  defp budget do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_BUDGET_CORES") || "") do
      {cores, ""} when cores > 0 -> cores
      _ -> Seat.load_cpus()
    end
  end

  @failure ~r/^\s*\d+\) /m
  @timeout ~r/ExUnit\.TimeoutError|\(exit\) :timeout|\*\* \(EXIT\) time out/

  # The number of failures in `message` when every one is a timeout, else 0.
  defp timeout_count(message) when is_binary(message) do
    blocks = message |> String.split(@failure) |> tl()

    if blocks != [] and Enum.all?(blocks, &Regex.match?(@timeout, &1)),
      do: length(blocks),
      else: 0
  end

  defp timeout_count(_message), do: 0

  @doc """
  Whether the landed `result` is an overload red, one `apply/4` reruns: a
  load-sensitive red whose load `watch/2` noted is at or over the ceiling. Such a red is
  no cheap red (`testing/FR-1308`): stopping the other steps on it would
  fail the gate its green rerun passes.
  """
  @spec over?(t(), Result.t()) :: boolean()
  def over?(state, result) do
    load = Agent.get(state.loads, &Map.get(&1, result.step.name))
    overload?(result, load, state.ceiling) or load_red?(result, load)
  end

  @doc """
  The steps of `results` that did not run and that only green overload reruns
  held back, directly or through another such step, in order.
  """
  @spec held_back([Result.t()]) :: [Gatehouse.Step.t()]
  def held_back(results) do
    passed = for result <- results, passed?(result), into: MapSet.new(), do: result.step.name

    results
    |> Enum.filter(&(&1.status == :blocked and &1.kind != :cheap_red))
    |> held_back(passed, [])
  end

  defp held_back(blocked, passed, held) do
    case Enum.split_with(blocked, fn result -> Enum.all?(result.blocked_by, &(&1 in passed)) end) do
      {[], _rest} ->
        held

      {now, rest} ->
        steps = Enum.map(now, & &1.step)
        held_back(rest, Enum.into(steps, passed, & &1.name), held ++ steps)
    end
  end

  @doc """
  `results` with each blocked step's `blocked_by` narrowed to the steps
  that did not pass, a green overload rerun counting as passed
  (`testing/FR-1401`).
  """
  @spec narrow([Result.t()]) :: [Result.t()]
  def narrow(results) do
    passed = for result <- results, passed?(result), into: MapSet.new(), do: result.step.name

    Enum.map(results, fn
      %Result{status: :blocked, blocked_by: by} = result when is_list(by) ->
        case Enum.reject(by, &(&1 in passed)) do
          [] -> result
          reds -> %{result | blocked_by: reds}
        end

      result ->
        result
    end)
  end

  @doc "Whether `result` is a green overload rerun, which passes its gate."
  @spec passed?(Result.t()) :: boolean()
  def passed?(%Result{status: :environment, kind: kind}) when kind in [:overload, :load_red],
    do: true

  def passed?(_result), do: false

  @doc """
  Reruns the failed `result` once on the least loaded seat under its
  ceiling; `first` the seat, load and ceiling it failed at, the gate it
  ran in (`:gate`, nil for a heavy one) and the `:deadline` of the wait for
  a seat. The final result, or `{:none, result,
  readings}` when no seat came under its ceiling by the deadline.
  """
  @spec rerun(Result.t(), map(), Path.t()) :: Result.t() | {:none, Result.t(), String.t()}
  def rerun(result, first, root) do
    name = result.step.name

    Mix.shell().info(
      "==> #{name}: failed at load #{Seat.number(first.load)} over #{limit_text(first)} on #{first.seat}; rerunning it once"
    )

    rerun_on(result, first, root, Map.get_lazy(first, :deadline, &deadline/0), [])
  end

  # A seat that refused before it ran the step is no rerun: the step is
  # rerun on another seat, this machine's included, and the refusal is only
  # a line (`testing/FR-1450`).
  defp rerun_on(result, first, root, deadline, refused) do
    name = result.step.name

    case pick(root, deadline, Enum.map(refused, &elem(&1, 0))) do
      {:ok, seat, reading} ->
        started = System.monotonic_time(:millisecond)
        files = not_passed(result)

        case run(seat, {name, files}, first[:gate], root, result) do
          {:refused, out, reason} ->
            Mix.shell().info(
              out <> "==> #{name}: #{seat.name} #{reason}; rerunning it on another seat"
            )

            rerun_on(result, first, root, deadline, [{seat, reason} | refused])

          {status, output} ->
            seconds = (System.monotonic_time(:millisecond) - started) / 1000
            both = both(result, first, {seat_name(seat, first), files}, reading, seconds)
            finish(result, status, output, both, root, Map.get(first, :kind, :overload))
        end

      {:none, readings} ->
        refusals = for {seat, reason} <- Enum.reverse(refused), do: "; #{seat.name} #{reason}"
        readings = readings <> Enum.join(refusals)
        {:none, no_seat(result, readings), readings}
    end
  end

  defp limit_text(%{kind: :load_red, budget: budget}), do: "budget #{budget}"
  defp limit_text(first), do: "ceiling #{Seat.number(first.ceiling)}"

  @doc false
  @spec finish(Result.t(), integer(), String.t(), map(), Path.t(), :overload | :load_red) ::
          Result.t()
  def finish(result, 0, _output, both, root, :load_red) do
    data = %{"step" => result.step.name, "budget" => both.budget, "timeouts" => both.timeouts}
    Gatehouse.Events.append(root, "step_load_red", Map.merge(data, both.data))
    %{result | status: :environment, kind: :load_red, message: both.load_red_line}
  end

  def finish(result, 0, _output, both, root, :overload) do
    Gatehouse.Events.append(
      root,
      "step_overload",
      %{"step" => result.step.name} |> Map.merge(both.data)
    )

    %{result | status: :environment, kind: :overload, message: both.line}
  end

  def finish(result, status, output, both, _root, :load_red) do
    if timeout_count(output) > 0 do
      message =
        join(
          "load-red: failed twice with timeouts alone, first on #{both.first}, then on #{both.second}",
          "first run:\n#{result.message}\nrerun, exit #{status}:\n#{output}"
        )

      %{result | status: :environment, kind: :load_red_again, message: message}
    else
      finish(result, status, output, both, nil, :overload)
    end
  end

  def finish(result, status, output, both, _root, :overload) do
    message =
      join(
        "first run (#{both.first}):\n#{result.message}",
        "rerun (#{both.second}), exit #{status}:\n#{output}"
      )

    %{result | message: message}
  end

  defp both(result, first, {seat, files}, reading, seconds) do
    base = both_lines(result, first, {seat, files}, reading, seconds)

    if first[:kind] == :load_red do
      Map.merge(base, %{
        budget: first.budget,
        timeouts: first.timeouts,
        load_red_line:
          "load-red: #{first.timeouts} timeouts alone at load #{Seat.number(first.load)} over budget #{first.budget}; failed on #{base.first}; passed on #{base.second}"
      })
    else
      base
    end
  end

  defp both_lines(result, first, {seat, files}, reading, seconds) do
    first_text =
      "#{first.seat}, load #{Seat.number(first.load)}/#{Seat.number(first.ceiling)}, #{round(result.seconds)} s"

    second_text =
      "#{seat}, load #{Seat.number(reading.load)}/#{Seat.number(reading.ceiling)}, #{round(seconds)} s" <>
        files_text(files)

    %{
      first: first_text,
      second: second_text,
      line: "overload: failed on #{first_text}; passed on #{second_text}",
      data: %{
        "first" => %{
          "seat" => first.seat,
          "load" => first.load,
          "ceiling" => first.ceiling,
          "seconds" => result.seconds
        },
        "rerun" => %{
          "seat" => seat,
          "load" => reading.load,
          "ceiling" => reading.ceiling,
          "seconds" => seconds,
          "files" => files
        }
      }
    }
  end

  defp files_text(nil), do: ""
  defp files_text(files), do: ", #{length(files)} files: #{Enum.join(files, ", ")}"

  defp seat_name(:local, first), do: first.seat
  defp seat_name(seat, _first), do: seat.name

  defp join(nil, text), do: text
  defp join(message, text), do: message <> "\n" <> text

  defp pick(root, deadline, refused, beat \\ nil) do
    beat = beat || %{started: now_ms(), last: now_ms()}
    readings = Enum.reject(readings(root), fn {seat, _} -> seat in refused end)
    under = for {seat, %{load: l, ceiling: c} = r} <- readings, is_number(l), l < c, do: {seat, r}

    cond do
      under != [] ->
        {seat, reading} =
          Enum.min_by(under, fn {seat, r} -> {r.load / r.ceiling, seat != :local} end)

        {:ok, seat, reading}

      System.monotonic_time(:millisecond) >= deadline ->
        {:none, Enum.map_join(readings, ", ", &reading_text/1)}

      true ->
        Process.sleep(min(@poll_ms, deadline - System.monotonic_time(:millisecond)))
        pick(root, deadline, refused, seat_beat(beat))
    end
  end

  defp rerun_beat(name, {started, active, beat}, now, {interval, sink}) do
    printed = :atomics.get(beat, 1)
    output = :atomics.get(active, 1)

    if now - max(printed, output) >= interval do
      sink.(
        Gatehouse.Heartbeat.line("overload", now - started, [
          {"#{name} rerun", now - started, now - output}
        ])
      )

      :atomics.put(beat, 1, now)
    end
  end

  defp seat_beat(beat) do
    now = now_ms()

    if now - beat.last >= Gatehouse.Heartbeat.interval_ms([]) do
      Mix.shell().info(
        Gatehouse.Heartbeat.line("overload", now - beat.started, [
          {"a seat under its ceiling", now - beat.started, nil}
        ])
      )

      %{beat | last: now}
    else
      beat
    end
  end

  defp now_ms, do: System.monotonic_time(:millisecond)

  defp readings(root) do
    local = {:local, %{name: Seat.name(root), load: Seat.load(), ceiling: Seat.ceiling(root)}}

    remote =
      for seat <- Remote.seats(root) do
        case Remote.report(seat) do
          {:ok, %{"load" => load, "ceiling" => ceiling}} ->
            {seat, %{name: seat.name, load: load, ceiling: ceiling}}

          other ->
            reason = with {:error, reason} <- other, do: reason
            {seat, %{name: seat.name, load: nil, ceiling: nil, error: reason}}
        end
      end

    [local | remote]
  end

  defp reading_text({_seat, %{name: name, error: reason}}),
    do: "#{name} not answering (#{inspect(reason)})"

  defp reading_text({_seat, %{name: name, load: load, ceiling: ceiling}}),
    do: "#{name} load #{Seat.number(load)} over ceiling #{Seat.number(ceiling)}"

  defp run(:local, step, _gate, root, result),
    do: local(step, root, deadline_ms: max(600_000, round((result.seconds || 0) * 3000)))

  defp run(seat, {name, files}, gate, root, _result),
    do: remote(seat, %{"kind" => kind(gate, name), "files" => files}, root)

  defp kind(:precommit, name), do: "precommit-step:" <> name
  defp kind(_gate, name), do: "step:" <> name

  @doc false
  @spec local({String.t(), [String.t()] | nil}, Path.t(), keyword()) :: {integer(), String.t()}
  def local({name, files}, root, opts \\ []) do
    quiet = opts[:quiet_ms] || @quiet_ms
    Mix.shell().info("==> #{name}: rerun starts in #{root}")
    started = System.monotonic_time(:millisecond)
    interval = Gatehouse.Heartbeat.interval_ms(opts)
    sink = Keyword.get(opts, :heartbeat, fn line -> Mix.shell().info(line) end)
    active = :atomics.new(1, [])
    :atomics.put(active, 1, started)
    beat = :atomics.new(1, [])
    :atomics.put(beat, 1, started)

    child =
      Gatehouse.Child.open(opts[:mix] || "mix", ["gatehouse.step", name | selection(files)],
        cd: root,
        root: root,
        deadline_ms: opts[:deadline_ms],
        hang_ms: opts[:hang_ms],
        env: [{"GATEHOUSE_PHASE_LOG", "1"} | Gatehouse.Config.child_env()],
        on_tick: fn ->
          now = System.monotonic_time(:millisecond)
          rerun_beat(name, {started, active, beat}, now, {interval, sink})

          if now - :atomics.get(active, 1) >= quiet,
            do: {:stop, :wait_notes},
            else: :ok
        end
      )

    {output, status, info} =
      Gatehouse.Child.reduce(child, "", fn data, output ->
        lines = String.split(data, "\n", trim: true)

        for line <- lines,
            String.starts_with?(line, "heavy run:"),
            do: Mix.shell().info("==> #{name}: #{line}")

        if Enum.any?(lines, &(not String.starts_with?(&1, "heavy run:"))),
          do: :atomics.put(active, 1, System.monotonic_time(:millisecond))

        output <> data
      end)

    stopped(output, status, info, name, quiet)
  end

  defp stopped(output, _status, %{ended_by: {:stop, :wait_notes}}, name, quiet) do
    message =
      "rerun of #{name} stopped: printed nothing but wait notes for #{Float.round(quiet / 60_000, 1)} min"

    Mix.shell().info("==> #{name}: #{message}")
    {124, output <> "\n" <> message}
  end

  defp stopped(output, status, info, name, _quiet) do
    case Gatehouse.Child.bound_line(info) do
      nil ->
        {status, output}

      line ->
        Mix.shell().info("==> #{name}: #{line}")
        {status, output <> "\n" <> line}
    end
  end

  defp selection(nil), do: ["--all"]
  defp selection(files), do: ["--files", Enum.join(files, ",")]

  defp remote(seat, ticket, root) do
    {:ok, io} = StringIO.open("")
    leader = Process.group_leader()
    Process.group_leader(self(), io)

    answer =
      try do
        Gatehouse.HeavyRun.away("#{ticket["kind"]} on #{seat.name}", fn ->
          Remote.run(Map.put(ticket, "root", root), seat)
        end)
      after
        Process.group_leader(self(), leader)
      end

    {_, out} = StringIO.contents(io)
    StringIO.close(io)

    case answer do
      {:ran, status} -> {status, out}
      {:refused, reason} -> {:refused, out, reason}
    end
  end

  defp deadline, do: System.monotonic_time(:millisecond) + wait_ms()

  defp wait_ms do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_OVERLOAD_WAIT_MS") || "") do
      {ms, ""} when ms >= 0 -> ms
      _ -> @wait_ms
    end
  end
end
