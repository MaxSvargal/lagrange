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
  a red rerun is failed with both outputs; no seat under its ceiling within
  10 minutes (`GATEHOUSE_OVERLOAD_WAIT_MS`) fails the step naming each
  seat's load. A rerun on another seat gives up this seat while it runs
  there (`Gatehouse.HeavyRun.away/2`, `testing/FR-1448`).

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
  alias Gatehouse.Result

  @wait_ms 600_000
  @poll_ms 15_000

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

  @doc """
  The results with their loads in `stats` and each overload red rerun once;
  `rerun` runs one (the default `rerun/3`).
  """
  @spec apply([Result.t()], t(), Path.t(), keyword()) :: [Result.t()]
  def apply(results, state, root, opts \\ []) do
    loads = Agent.get(state.loads, & &1)
    rerun = Keyword.get(opts, :rerun, &rerun/3)

    for result <- results do
      load = loads[result.step.name]
      result = with_load(result, load, state.ceiling)

      cond do
        not overload?(result, load, state.ceiling) ->
          result

        late = too_late(result, reruns_until()) ->
          %{result | message: join(result.message, late)}

        true ->
          rerun.(
            result,
            %{seat: state.seat, load: load, ceiling: state.ceiling, gate: state.gate},
            root
          )
      end
    end
  end

  # testing/FR-1422/S4: a rerun as long as the first run that cannot end
  # before `GATEHOUSE_RERUNS_UNTIL` (`deployment/FR-1679`) would run the gate
  # into its wall stop and hide this red; the red stands with this line.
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

  defp with_load(result, nil, _ceiling), do: result

  defp with_load(result, load, ceiling),
    do: %{
      result
      | stats: Map.merge(result.stats || %{}, %{"load_max" => load, "ceiling" => ceiling})
    }

  defp overload?(%Result{status: :failed}, load, ceiling) when is_number(load),
    do: load >= ceiling

  defp overload?(_result, _load, _ceiling), do: false

  @doc """
  Whether the landed `result` is an overload red, one `apply/4` reruns: a
  red whose load `watch/2` noted is at or over the ceiling. Such a red is
  no cheap red (`testing/FR-1308`): stopping the other steps on it would
  fail the gate its green rerun passes.
  """
  @spec over?(t(), Result.t()) :: boolean()
  def over?(state, result) do
    load = Agent.get(state.loads, &Map.get(&1, result.step.name))
    overload?(result, load, state.ceiling)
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

  @doc "Whether `result` is a green overload rerun, which passes its gate."
  @spec passed?(Result.t()) :: boolean()
  def passed?(%Result{status: :environment, kind: :overload}), do: true
  def passed?(_result), do: false

  @doc """
  Reruns the failed `result` once on the least loaded seat under its
  ceiling; `first` the seat, load and ceiling it failed at and the gate it
  ran in (`:gate`, nil for a heavy one). The final result.
  """
  @spec rerun(Result.t(), map(), Path.t()) :: Result.t()
  def rerun(result, first, root) do
    name = result.step.name

    Mix.shell().info(
      "==> #{name}: failed at load #{Seat.number(first.load)} over ceiling #{Seat.number(first.ceiling)} on #{first.seat}; rerunning it once"
    )

    rerun_on(result, first, root, deadline(), [])
  end

  # A seat that refused before it ran the step is no rerun: the step is
  # rerun on another seat, this machine's included, and the refusal is only
  # a line (`testing/FR-1450`).
  defp rerun_on(result, first, root, deadline, refused) do
    name = result.step.name

    case pick(root, deadline, Enum.map(refused, &elem(&1, 0))) do
      {:ok, seat, reading} ->
        started = System.monotonic_time(:millisecond)

        case run(seat, name, first[:gate], root) do
          {:refused, out, reason} ->
            Mix.shell().info(
              out <> "==> #{name}: #{seat.name} #{reason}; rerunning it on another seat"
            )

            rerun_on(result, first, root, deadline, [{seat, reason} | refused])

          {status, output} ->
            seconds = (System.monotonic_time(:millisecond) - started) / 1000
            both = both(result, first, seat_name(seat, first), reading, seconds)
            finish(result, status, output, both, root)
        end

      {:none, readings} ->
        refusals = for {seat, reason} <- Enum.reverse(refused), do: "; #{seat.name} #{reason}"

        %{
          result
          | message:
              join(
                result.message,
                "no seat came under its ceiling within #{div(wait_ms(), 60_000)} minutes for the rerun: #{readings}#{refusals}"
              )
        }
    end
  end

  defp finish(result, 0, _output, both, root) do
    Gatehouse.Events.append(
      root,
      "step_overload",
      %{"step" => result.step.name} |> Map.merge(both.data)
    )

    %{result | status: :environment, kind: :overload, message: both.line}
  end

  defp finish(result, status, output, both, _root) do
    message =
      join(
        "first run (#{both.first}):\n#{result.message}",
        "rerun (#{both.second}), exit #{status}:\n#{output}"
      )

    %{result | message: message}
  end

  defp both(result, first, seat, reading, seconds) do
    first_text =
      "#{first.seat}, load #{Seat.number(first.load)}/#{Seat.number(first.ceiling)}, #{round(result.seconds)} s"

    second_text =
      "#{seat}, load #{Seat.number(reading.load)}/#{Seat.number(reading.ceiling)}, #{round(seconds)} s"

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
          "seconds" => seconds
        }
      }
    }
  end

  defp seat_name(:local, first), do: first.seat
  defp seat_name(seat, _first), do: seat.name

  defp join(nil, text), do: text
  defp join(message, text), do: message <> "\n" <> text

  # The seat to rerun on: the lowest load per ceiling among those under it,
  # asked again every 15 s until the deadline.
  defp pick(root, deadline, refused) do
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
        Process.sleep(min(@poll_ms, wait_ms()))
        pick(root, deadline, refused)
    end
  end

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

  defp run(:local, name, _gate, root), do: local(name, root)
  defp run(seat, name, gate, root), do: remote(seat, kind(gate, name), root)

  defp kind(:precommit, name), do: "precommit-step:" <> name
  defp kind(_gate, name), do: "step:" <> name

  defp local(name, root) do
    {out, status} =
      System.cmd("mix", ["gatehouse.step", name, "--all"],
        cd: root,
        env: Gatehouse.Config.child_env(),
        stderr_to_stdout: true
      )

    {status, out}
  end

  defp remote(seat, kind, root) do
    {:ok, io} = StringIO.open("")
    leader = Process.group_leader()
    Process.group_leader(self(), io)

    answer =
      try do
        Gatehouse.HeavyRun.away("#{kind} on #{seat.name}", fn ->
          Remote.run(%{"root" => root, "kind" => kind}, seat)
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
