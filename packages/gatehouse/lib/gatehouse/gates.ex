defmodule Gatehouse.Gates do
  @moduledoc """
  Runs a gate's steps and reports every failure in one run: steps ready
  together run side by side, a step whose prerequisite failed is skipped
  naming it, and the summary names each failed step's fix. The gate's steps
  come from `gates:` in `.gatehouse.exs`, a `Gatehouse.Gate` module or a
  keyword of built-in steps (`Gatehouse.Steps`).
  """
  @moduledoc tier: :public

  alias Gatehouse.{Config, FailFast, Result, SourceCache, Step}
  alias Gatehouse.Gates.{Cheap, DepsCompile, Overload, Yield}

  @compile_step "compile"
  @note_width 120
  @tempfail 75
  @tiers_env "GATEHOUSE_TIERS"

  @doc """
  Runs `steps` and returns a result per step, in list order. A step starts
  once every step it `needs` or starts `after` has finished (a step with
  `after: []` starts at once and holds back no later step), and runs unless
  a step it `needs` did not pass; steps ready together run side by side, each
  output line prefixed with the step's name (`testing/FR-072`). A step with a
  `slot` starts its run only once it holds a lane slot and a machine seat
  (`testing/FR-1115`). `opts`:
  `changed:` the changed paths (a scoped step whose scope they cannot affect
  is `:unaffected`), `:diff` to read them with `changed/0` when each scoped
  step starts, or `nil` to run every step whole; `planner:` `(scope, paths -> :skip
  | {:run, argv})`; `passed:` the step names, or a `(step -> boolean | detail)`
  where a binary is the warning recorded with it and `{:key, key, warning}` a pass
  on the step's input key, reported `:cached` without running (`testing/FR-1343`); `on_result:` called with each result as it lands; `before_step:`
  called with each step that runs, before it starts; `classify:` called with a
  failed step's message, a kind other than `nil` ends the step `:environment`
  (`testing/FR-1059`); `yield:` the options of `Gatehouse.Gates.Yield.start/1`,
  which lowers the CPU priority of the other steps while a `suites` step has
  a lane running or waiting (`testing/FR-1313`); `cheap:` the names of the
  cheap stage, whose first failed step lets the started cheap steps finish,
  stops every other running step and starts none, each of them `:blocked`
  with `kind: :cheap_red` (`testing/FR-1308`); `overload:` a `(result -> boolean)`
  naming an overload red (`testing/FR-1349`), which is no cheap red; `busy:` a `(since -> boolean)` telling
  whether the seat was over its load ceiling since a monotonic millisecond time, under
  which a silent step gets four silences (`testing/FR-12211`); `budget_s:` the seconds the
  whole run may take, past which it prints a `budget:` line naming `gate:`
  (`gates/FR-027`), as a step does past its own `budget_s`; `max_parallel:`
  the most steps that run side by side, so steps that share a loaded disk do
  not all wait on it at once (`gates/FR-028`); `warns:` the date and OpenSpec
  directory of `Gatehouse.Warns.option/3`, given by the push and process
  gates, past which a warned step ends `:failed` (`verification/FR-1176`).

  A step with `tier: :cheap` runs before every other step: each step outside
  the tier needs every cheap step, unless that cheap step waits on it, so a
  cheap red skips them, naming the cheap steps that failed, and every cheap
  step still reports. `GATEHOUSE_TIERS=off` adds no `needs` (`testing/FR-1292`).

  The steps of one run share one `Gatehouse.SourceCache` memo, joined in
  each step's process, so a file the steps read is read once per run; the
  memo ends with the run (`testing/FR-1293`).

  A step's run function gives its outcome: `{:error, message}` or a raise is
  `:failed`, `{:warned, detail}` found a problem and does not block,
  `{:skipped, reason}` did not look, `:earlier` found every item it judges
  passed on its key and started nothing, counted with the steps passed
  earlier (`testing/FR-1306`), and anything else is `:ok` (`testing/FR-923`).
  """
  @spec run([Step.t()], keyword()) :: [Result.t()]
  def run(steps, opts \\ []) do
    preload()

    case Gatehouse.Tools.missing(due_with_tools(steps, opts)) do
      [] -> run_due(steps, opts)
      missing -> tools_missing(steps, missing, opts)
    end
  end

  # testing/FR-1106: the steps that declare tools and will run: neither
  # passed earlier nor skipped by the diff. Only these need their tools.
  defp due_with_tools(steps, opts) do
    passed = passed_fun(Keyword.get(opts, :passed, []))
    planner = Keyword.get(opts, :planner, &Gatehouse.Planner.Whole.plan/2)
    changed = Keyword.get(opts, :changed)

    for %Step{tools: [_ | _]} = step <- steps,
        Gatehouse.Tools.missing([step]) != [],
        !passed.(step),
        due?(step, changed, planner),
        do: step
  end

  defp due?(step, changed, planner) do
    scoped? = Gatehouse.Planner.scoped?(step)
    changed = if changed == :diff and scoped?, do: changed(), else: changed
    not (scoped? and is_list(changed) and Gatehouse.Planner.plan(step, changed, planner) == :skip)
  end

  # testing/FR-1106: a missing tool starts no step. Each step needing one ends
  # `environment`, kind `tool`; every other step is blocked by them.
  defp tools_missing(steps, missing, opts) do
    line = Gatehouse.Tools.line(missing, steps, Config.root())
    Mix.shell().error(line)
    needing = missing |> Enum.flat_map(&elem(&1, 1)) |> Enum.uniq()
    on_result = Keyword.get(opts, :on_result, fn _ -> :ok end)

    for step <- steps do
      result =
        if step.name in needing,
          do: %Result{step: step, status: :environment, kind: :tool, message: line},
          else: %Result{step: step, status: :blocked, blocked_by: needing, kind: :environment}

      on_result.(result)
      result
    end
  end

  defp run_due(steps, opts) do
    Gatehouse.Steal.note()
    {waits, tier} = tiered(steps)
    # testing/FR-1124: a build writer this run leaves out keeps no lane waiting.
    Gatehouse.Tests.BuildRegistry.only(Enum.map(steps, & &1.name))

    ctx = %{
      changed: Keyword.get(opts, :changed),
      planner: Keyword.get(opts, :planner, &Gatehouse.Planner.Whole.plan/2),
      passed: passed_fun(Keyword.get(opts, :passed, [])),
      on_result: Keyword.get(opts, :on_result, fn _ -> :ok end),
      before_step: Keyword.get(opts, :before_step, fn _ -> :ok end),
      classify: Keyword.get(opts, :classify, fn _message -> nil end),
      waits: waits,
      tier: tier,
      yield: if(Enum.any?(steps, & &1.suites), do: Yield.start(Keyword.get(opts, :yield, []))),
      cheap: MapSet.new(Keyword.get(opts, :cheap, [])),
      fast_red: Keyword.get(opts, :fast_red),
      overload: Keyword.get(opts, :overload, fn _result -> false end),
      max_parallel: Keyword.get(opts, :max_parallel),
      priorities: Keyword.get(opts, :priorities, %{}),
      warns: Keyword.get(opts, :warns),
      steps: steps,
      ready_at: %{},
      red: nil,
      gate: to_string(Keyword.get(opts, :gate, "gate")),
      cwd: File.cwd!(),
      heartbeat_ms: Gatehouse.Heartbeat.interval_ms(opts),
      heartbeat: Keyword.get(opts, :heartbeat, &IO.puts/1),
      silent_ms: silent_ms(opts),
      busy: Keyword.get(opts, :busy, fn _since -> false end),
      out: stamped(),
      started: System.monotonic_time(:millisecond)
    }

    started = ctx.started

    SourceCache.memoized(fn memo ->
      ctx = Map.put(ctx, :memo, memo)

      try do
        done = schedule(steps, %{}, %{}, ctx)
        over_budget(Keyword.get(opts, :gate, "gate"), opts[:budget_s], started)
        Enum.map(steps, &Map.fetch!(done, &1.name))
      after
        Yield.stop(ctx.yield)
      end
    end)
  end

  defp over_budget(_name, nil, _started), do: :ok

  defp over_budget(name, budget, started) do
    seconds = (System.monotonic_time(:millisecond) - started) / 1000

    if seconds > budget,
      do:
        Mix.shell().info([
          :yellow,
          "budget: #{name} took #{:erlang.float_to_binary(seconds, decimals: 1)} s, " <>
            "over its #{budget} s budget",
          :reset
        ])
  end

  @doc false
  @spec waits([Step.t()]) :: %{String.t() => [String.t()]}
  def waits(steps) do
    steps |> tiered() |> elem(0)
  end

  defp declared_waits(steps) do
    names = MapSet.new(steps, & &1.name)

    steps
    |> Enum.map_reduce(nil, fn step, previous ->
      waits = step.needs ++ (step.after || List.wrap(previous))
      anchor = if step.after == [], do: previous, else: step.name
      {{step.name, Enum.filter(waits, &MapSet.member?(names, &1))}, anchor}
    end)
    |> elem(0)
    |> Map.new()
  end

  # testing/FR-1292: the waits with the cheap tier first, and the cheap steps
  # each other step needs because of the tier. A cheap step keeps only the
  # edges it declares to a step outside the tier, and a step a cheap step
  # waits on, directly or not, does not need that cheap step.
  defp tiered(steps) do
    declared = declared_waits(steps)
    cheap = for %Step{tier: :cheap, name: name} <- steps, do: name

    if cheap == [] or Config.env(@tiers_env) == "off" do
      {declared, %{}}
    else
      tier = MapSet.new(cheap)

      waits =
        Map.new(steps, fn step ->
          waits = declared[step.name]

          if MapSet.member?(tier, step.name) and step.after == nil,
            do: {step.name, Enum.filter(waits, &(MapSet.member?(tier, &1) or &1 in step.needs))},
            else: {step.name, waits}
        end)

      for %Step{name: other} <- steps,
          not MapSet.member?(tier, other),
          name <- cheap,
          reduce: {waits, %{}} do
        {waits, needs} ->
          if reaches?(waits, [name], other, MapSet.new()),
            do: {waits, needs},
            else:
              {Map.update!(waits, other, &Enum.uniq(&1 ++ [name])),
               Map.update(needs, other, [name], &(&1 ++ [name]))}
      end
    end
  end

  defp reaches?(_waits, [], _to, _seen), do: false
  defp reaches?(_waits, [to | _], to, _seen), do: true

  defp reaches?(waits, [name | rest], to, seen) do
    if MapSet.member?(seen, name),
      do: reaches?(waits, rest, to, seen),
      else: reaches?(waits, Map.get(waits, name, []) ++ rest, to, MapSet.put(seen, name))
  end

  defp schedule(pending, running, done, ctx) do
    ready =
      if ctx.red,
        do: pending,
        else:
          Enum.filter(pending, fn step ->
            Enum.all?(ctx.waits[step.name], &is_map_key(done, &1))
          end)

    ctx = ready_at(ctx, ready)

    settled = for step <- ready, result = settle(step, done, ctx), do: result

    cond do
      settled != [] ->
        done = Enum.reduce(settled, done, &finish(&1, &2, ctx))
        schedule(pending -- Enum.map(settled, & &1.step), running, done, ctx)

      match?([_], ready) and running == %{} ->
        [step] = ready
        land(plan_step(step, ctx), pending -- ready, running, done, ctx)

      ready != [] and slots(ready, running, ctx) > 0 ->
        now = ready |> prioritize(ctx) |> Enum.take(slots(ready, running, ctx))
        running = Map.merge(running, Map.new(now, &start(&1, ctx)))
        schedule(pending -- now, running, done, ctx)

      running != %{} ->
        receive do
          {ref, %Result{} = result} when is_map_key(running, ref) ->
            Process.demonitor(ref, [:flush])
            land(result, pending, Map.delete(running, ref), done, ctx)
        after
          ctx.heartbeat_ms ->
            case silent(running, ctx) do
              nil ->
                heartbeat(running, ctx)
                schedule(pending, running, done, ctx)

              {ref, result} ->
                land(result, pending, Map.delete(running, ref), done, ctx)
            end
        end

      pending == [] ->
        done

      true ->
        raise ArgumentError,
              "steps that wait on each other: #{Enum.map_join(pending, ", ", & &1.name)}"
    end
  end

  # testing/FR-1400: the VM's working directory is the gate's root as each step lands.
  defp moved(result, ctx) do
    case File.cwd!() do
      cwd when cwd == ctx.cwd ->
        result

      cwd ->
        File.cd!(ctx.cwd)

        text =
          "moved the VM's working directory to #{cwd}; the step that landed is the likely mover, not a proven one"

        message = if result.message, do: result.message <> "\n" <> text, else: text
        %{result | status: :failed, message: message}
    end
  end

  defp stamped do
    atomics = :atomics.new(1, [])
    stamp(atomics)
    atomics
  end

  defp stamp(atomics), do: :atomics.put(atomics, 1, System.monotonic_time(:millisecond))

  defp since(atomics, now), do: now - :atomics.get(atomics, 1)

  # testing/FR-1399: one line when nothing was printed for a heartbeat.
  defp heartbeat(running, ctx) do
    now = System.monotonic_time(:millisecond)

    if since(ctx.out, now) >= ctx.heartbeat_ms do
      waiting =
        for {_ref, run} <- running do
          seen = if :atomics.get(run.last, 1) != 0, do: since(run.last, now)
          {run.step.name, now - run.started, seen}
        end

      ctx.heartbeat.(Gatehouse.Heartbeat.line(ctx.gate, now - ctx.started, waiting))
      stamp(ctx.out)
    end
  end

  # The silence a running step may keep: `:silent_ms`, else GATEHOUSE_STEP_SILENT_S
  # (900 s), nil for none.
  defp silent_ms(opts) do
    case Keyword.fetch(opts, :silent_ms) do
      {:ok, ms} ->
        ms

      :error ->
        case Integer.parse(Config.env("GATEHOUSE_STEP_SILENT_S") || "900") do
          {s, ""} when s > 0 -> s * 1000
          _ -> nil
        end
    end
  end

  @busy_silences 4

  # testing/FR-9173: the first running step that printed nothing for its silence, stopped and red with its name.
  defp silent(_running, %{silent_ms: nil}), do: nil

  defp silent(running, ctx) do
    now = System.monotonic_time(:millisecond)

    Enum.find_value(running, fn {ref, run} ->
      quiet = if :atomics.get(run.last, 1) != 0, do: since(run.last, now), else: now - run.started

      limit =
        if quiet >= ctx.silent_ms and ctx.busy.(now - quiet),
          do: @busy_silences * ctx.silent_ms,
          else: ctx.silent_ms

      if quiet >= limit do
        stop(run, ctx)
        Process.demonitor(ref, [:flush])
        seconds = div(quiet, 1000)

        message =
          "#{run.step.name} printed nothing for #{seconds} s, past its silence of " <>
            "#{div(limit, 1000)} s (GATEHOUSE_STEP_SILENT_S); stopped"

        Mix.shell().error(message)

        {ref,
         %Result{
           step: run.step,
           status: :failed,
           seconds: (now - run.started) / 1000,
           message: message,
           owner: owner(run.step.fix)
         }}
      end
    end)
  end

  defp prioritize(ready, %{priorities: scores}) when map_size(scores) == 0, do: ready

  defp prioritize(ready, ctx) do
    score = fn step -> ctx.priorities[Gatehouse.Events.key(step.name)] end
    ranked = Enum.filter(ready, score) |> Enum.sort_by(score, :desc)

    {steps, []} =
      Enum.map_reduce(ready, ranked, fn step, remaining ->
        if score.(step), do: {hd(remaining), tl(remaining)}, else: {step, remaining}
      end)

    steps
  end

  defp ready_at(ctx, ready) do
    now = System.monotonic_time(:millisecond)
    %{ctx | ready_at: Enum.reduce(ready, ctx.ready_at, &Map.put_new(&2, &1.name, now))}
  end

  defp slots(ready, _running, %{max_parallel: nil}), do: length(ready)
  defp slots(_ready, running, ctx), do: ctx.max_parallel - map_size(running)

  defp passed_fun(passed) when is_function(passed, 1), do: passed
  defp passed_fun(names) when is_list(names), do: &(&1.name in names)

  defp settle(step, _done, %{red: red}) when red != nil, do: not_run(step, red)

  defp settle(step, done, ctx) do
    blockers =
      Enum.filter(
        Enum.uniq(step.needs ++ Map.get(ctx.tier, step.name, [])),
        &(done[&1] && done[&1].status in [:failed, :blocked, :environment])
      )

    environmental? = Enum.any?(blockers, &(done[&1].status == :environment or done[&1].kind))

    earlier = ctx.passed.(step)

    cond do
      step.name == @compile_step and idle?(step, ctx) ->
        %Result{step: step, status: :unaffected, message: "no step that needs it runs"}

      match?({:key, _, _}, earlier) ->
        {:key, key, warning} = earlier
        %Result{step: step, status: :cached, message: warning, kind: :key, key: key}

      is_binary(earlier) ->
        %Result{step: step, status: :earlier, message: earlier}

      earlier ->
        %Result{step: step, status: :earlier}

      blockers != [] ->
        %Result{
          step: step,
          status: :blocked,
          blocked_by: blockers,
          kind: if(environmental?, do: :environment)
        }

      true ->
        nil
    end
  end

  # testing/FR-1343: `compile` is idle when each step that needs it is
  # passed (on this tree or its key) or out of the diff's reach.
  defp idle?(compile, ctx) do
    needing = Enum.filter(ctx.steps, &(compile.name in &1.needs))

    changed =
      if ctx.changed == :diff and Enum.any?(needing, &Gatehouse.Planner.scoped?/1),
        do: changed(),
        else: ctx.changed

    needing != [] and
      Enum.all?(needing, fn step ->
        ctx.passed.(step) ||
          (Gatehouse.Planner.scoped?(step) and is_list(changed) and
             Gatehouse.Planner.plan(step, changed, ctx.planner) == :skip)
      end)
  end

  # testing/FR-1124: a build writer that ends, run or not, marks what it still holds.
  defp finish(result, done, ctx) do
    result = Gatehouse.Warns.judge(result, ctx.warns)
    Gatehouse.Tests.BuildRegistry.ended(result.step.name, result.status)
    ctx.on_result.(result)
    stamp(ctx.out)
    Map.put(done, result.step.name, result)
  end

  defp land(result, pending, running, done, ctx) do
    done = finish(moved(result, ctx), done, ctx)

    result = Map.fetch!(done, result.step.name)
    {running, done, ctx} = cheap_red(result, running, done, ctx)
    schedule(pending, running, done, ctx)
  end

  # testing/FR-1308: the first failed cheap step stops each running step
  # outside the cheap stage; the cheap ones run to their end.
  defp cheap_red(
         %Result{status: :failed, step: %Step{name: name}} = result,
         running,
         done,
         %{red: nil} = ctx
       ) do
    if not ctx.overload.(result) and
         (MapSet.member?(ctx.cheap, name) or Cheap.fast?(result, ctx.fast_red)) do
      ctx = %{ctx | red: name}

      {stopped, running} =
        Map.split_with(running, fn {_ref, run} -> not MapSet.member?(ctx.cheap, run.step.name) end)

      done =
        Enum.reduce(stopped, done, fn {_ref, run}, done ->
          stop(run, ctx)
          finish(not_run(run.step, name), done, ctx)
        end)

      {running, done, ctx}
    else
      {running, done, ctx}
    end
  end

  defp cheap_red(_result, running, done, ctx), do: {running, done, ctx}

  defp not_run(step, red),
    do: %Result{step: step, status: :blocked, blocked_by: [red], kind: :cheap_red}

  # ⚠️ The OS processes its ports opened are found first, while their owners live.
  defp stop(%{task: task, lines: lines}, ctx) do
    {beam, os} = Yield.processes(lines)
    Task.shutdown(task, :brutal_kill)
    Enum.each(beam, &Process.exit(&1, :kill))

    if os != [],
      do:
        System.cmd("kill", ["-KILL" | Enum.map(os, &Integer.to_string/1)], stderr_to_stdout: true)

    Process.exit(lines, :kill)
    Yield.done(ctx.yield, lines)
  end

  # ⚠️ The step's output process is not linked to the gate, so a stop that kills it ends
  # nothing else; the task links it, so it ends with the task.
  defp start(step, ctx) do
    target = Process.group_leader()
    last = :atomics.new(1, [])
    lines = spawn(fn -> prefix_lines(target, "[#{step.name}] ", "", [last, ctx.out]) end)

    task =
      Task.async(fn ->
        Process.link(lines)
        Process.group_leader(self(), lines)
        Yield.step(ctx.yield, lines, step)

        try do
          SourceCache.memoized(ctx.memo, fn -> plan_step(step, ctx) end)
        after
          Yield.done(ctx.yield, lines)
          send(lines, {:flush, self()})

          receive do
            :flushed -> :ok
          end
        end
      end)

    {task.ref,
     %{
       step: step,
       task: task,
       lines: lines,
       last: last,
       started: System.monotonic_time(:millisecond)
     }}
  end

  defp prefix_lines(target, prefix, partial, stamps) do
    receive do
      {:io_request, from, reply_as, {:put_chars, encoding, chars}} ->
        send(from, {:io_reply, reply_as, :ok})

        prefix_lines(
          target,
          prefix,
          put_lines(target, prefix, partial, chars, encoding, stamps),
          stamps
        )

      {:io_request, from, reply_as, {:put_chars, encoding, m, f, a}} ->
        send(from, {:io_reply, reply_as, :ok})

        prefix_lines(
          target,
          prefix,
          put_lines(target, prefix, partial, apply(m, f, a), encoding, stamps),
          stamps
        )

      {:io_request, _from, _reply_as, _request} = request ->
        send(target, request)
        prefix_lines(target, prefix, partial, stamps)

      {:flush, from} ->
        if partial != "", do: IO.write(target, [prefix, partial, "\n"])
        send(from, :flushed)
    end
  end

  defp put_lines(target, prefix, partial, chars, encoding, stamps) do
    text =
      case :unicode.characters_to_binary(chars, encoding) do
        text when is_binary(text) -> text
        _ -> chars |> IO.iodata_to_binary() |> String.replace_invalid()
      end

    {lines, [rest]} = (partial <> text) |> String.split("\n") |> Enum.split(-1)

    if lines != [] do
      IO.write(target, Enum.map(lines, &[prefix, &1, "\n"]))
      Enum.each(stamps, &stamp/1)
    end

    rest
  end

  defp printable(%Result{message: message} = result) when is_binary(message),
    do: %{result | message: String.replace_invalid(message)}

  defp printable(result), do: result

  defp plan_step(step, ctx) do
    scoped? = Gatehouse.Planner.scoped?(step)
    changed = if ctx.changed == :diff and scoped?, do: changed(), else: ctx.changed

    plan =
      if scoped? and is_list(changed),
        do: Gatehouse.Planner.plan(step, changed, ctx.planner),
        else: {:run, []}

    case plan do
      :skip ->
        %Result{step: step, status: :unaffected}

      {:warn, text} ->
        Mix.shell().info([:yellow, "==> #{step.name}: #{text}", :reset])
        %Result{step: step, status: :warned, message: text}

      {:run, argv} ->
        ctx.before_step.(step)
        timed(step, step.args ++ argv, ctx)
    end
  end

  defp timed(%Step{slot: nil} = step, argv, ctx), do: counted(step, argv, ctx)

  defp timed(%Step{slot: kind} = step, argv, ctx) do
    Gatehouse.Tests.Lanes.with_slot(
      nil,
      fn ->
        Gatehouse.HeavyRun.slot("step #{step.name}", fn _seat -> counted(step, argv, ctx) end)
      end,
      kind
    )
  end

  defp counted(step, argv, ctx) do
    Mix.shell().info([:cyan, "==> #{step.name}", :reset])
    started = System.monotonic_time(:millisecond)
    cap = Gatehouse.Capped.cap(:step)
    measure = Gatehouse.Capped.measure()

    {status, message, peak, stats} =
      case Gatehouse.Capped.run(
             fn ->
               Config.with_scoped(:gate_step, step.name, fn ->
                 with_cpu(fn -> SourceCache.memoized(ctx.memo, fn -> raced(step, argv) end) end)
               end)
             end,
             cap,
             sample: true,
             measure: measure
           ) do
        {:ok, {{status, message}, stats}, peak} ->
          {status, message, peak, stats}

        {:killed, peak} ->
          {:failed, "killed over its heap cap of #{Gatehouse.Capped.mb(cap)} MB", peak, %{}}

        {:over_ceiling, text, peak} ->
          {:failed, text, peak, %{}}

        {:exit, reason} ->
          {:failed, "exited: #{inspect(reason)}", 0, %{}}
      end

    stats = if measure == :sampled, do: Map.put(stats, "peak_by", "sampled"), else: stats
    stats = Map.put(stats, "queued_ms", started - Map.get(ctx.ready_at, step.name, started))

    if path = stats["build_race"],
      do: Mix.shell().error("environment: build race in #{step.name}: #{path}; ran it once more")

    if call = stats["rerun"],
      do:
        Mix.shell().error(
          "environment: #{step.name} exited on a timed-out call to #{call}; ran it once more"
        )

    seconds = (System.monotonic_time(:millisecond) - started) / 1000
    if step.budget_s, do: over_budget(step.name, step.budget_s, started)

    kind =
      if status == :failed and message,
        do: tool_kind(message, step) || host_kind(message) || ctx.classify.(message)

    message = if kind == :tool, do: tool_message(message, step), else: message
    status = if kind, do: :environment, else: status
    if status in [:failed, :environment] and message, do: Mix.shell().error(message)

    %Result{
      step: step,
      status: status,
      seconds: seconds,
      message: message,
      peak: peak,
      kind: kind,
      stats: stats,
      owner: owner(step.fix),
      argv: argv
    }
  end

  # testing/FR-1106/S3: a step that could not start an executable not on
  # `PATH` is the machine's, declared in `tools:` or not.
  defp tool_kind(message, step),
    do: if(Gatehouse.Tools.unstarted(message, step) != [], do: :tool)

  defp tool_message(message, step) do
    names = Gatehouse.Tools.unstarted(message, step)

    Gatehouse.Tools.line(Enum.map(names, &{&1, [step.name]}), [step], Config.root()) <>
      "\n" <> message
  end

  defp with_cpu(run) do
    Gatehouse.StepCpu.start()
    {outcome, stats} = run.()

    case Gatehouse.StepCpu.stop() do
      nil ->
        {outcome, stats}

      cpu_s ->
        cpu_s = Float.round(cpu_s + Map.get(stats, "container_cpu_seconds", 0), 2)
        {outcome, Map.put(stats, "cpu_s", cpu_s)}
    end
  end

  defp preload do
    with :ok <- Application.ensure_loaded(:gatehouse),
         modules when is_list(modules) <- Application.spec(:gatehouse, :modules),
         do: :code.ensure_modules_loaded(modules)
  end

  defp owner({:person, _command}), do: :person
  defp owner(_fix), do: :agent

  # testing/FR-1230: a file error under a build's consolidated protocols is
  # another command's write, so the step runs once more; a second failure is
  # the step's own. `stats` records the first run's path.
  defp raced(step, argv) do
    first = attempt(step, argv)

    with {{:failed, message}, _stats} <- first do
      cond do
        path = Gatehouse.Environment.build_race(message) ->
          {outcome, stats} = attempt(step, argv)
          {outcome, Map.put(stats, "build_race", path)}

        call = rerun_call(message) ->
          {outcome, stats} = attempt(step, argv)
          {outcome, Map.put(stats, "rerun", call)}

        true ->
          first
      end
    else
      _ -> first
    end
  end

  # gates/FR-033: an exit on a timed-out call to `:application_controller`, or
  # to any process while the host stalls, runs the step once more, and
  # `stats["rerun"]` names the call so the step's ledger row records it.
  @timed_out ~r/\Aexited: \{:timeout, \{(?:GenServer|:gen_server), :call, \[([^,\]]+)/

  defp rerun_call(message) do
    case Regex.run(@timed_out, message, capture: :all_but_first) do
      [":application_controller" = call] -> call
      [call] -> if Gatehouse.HeavyRun.Room.stalled?(), do: call
      nil -> nil
    end
  end

  # testing/FR-1059: a step still timed out on a call while the host stalls is the host's, not the code's.
  defp host_kind(message),
    do: if(Regex.match?(@timed_out, message) and Gatehouse.HeavyRun.Room.stalled?(), do: :host)

  defp attempt(step, argv) do
    Process.put(:gatehouse_step, step.name)
    outcome = outcome(step, argv)
    Process.delete(:gatehouse_step)
    {outcome, Process.delete(:gatehouse_step_stats) || %{}}
  end

  defp outcome(step, argv) do
    case step.run.(argv) do
      {:ok, %{judged: _, scope: _} = report} ->
        Mix.shell().info(judged_line(step, report))
        {:ok, nil}

      {:error, message} ->
        {:failed, message}

      {:warned, detail} ->
        {:warned, detail}

      {:skipped, reason} ->
        {:skipped, reason}

      :earlier ->
        {:earlier, nil}

      :noop ->
        {:failed, "the step ran nothing"}

      _ ->
        {:ok, nil}
    end
  rescue
    error -> {:failed, Exception.message(error)}
  catch
    :exit, reason -> {:failed, "exited: #{inspect(reason)}"}
  end

  # The line of a step that judged a set of items (`testing/FR-1235`): its
  # scope and how many it judged; a step that judged none says "0" and why.
  @doc false
  @spec judged_line(Step.t(), map()) :: String.t()
  def judged_line(%Step{name: name}, %{judged: judged, scope: scope} = report) do
    unit = Map.get(report, :unit, "items")
    reason = if judged == 0 and report[:note], do: ": " <> report.note, else: ""
    "#{name}: scope #{scope}, #{judged} #{unit} judged#{reason}"
  end

  # The closing line of a green gate (`testing/FR-1235`): the base commit and
  # where it came from, and the tree the verdict is about.
  @doc false
  @spec pass_line(atom() | String.t(), Path.t()) :: String.t()
  def pass_line(gate, root) do
    tree = tree_hash(root)
    suffix = if tree, do: ", tree #{String.slice(tree, 0, 12)}", else: ""
    "#{gate}: green on base #{Gatehouse.Base.named(root)}#{suffix}"
  end

  @doc false
  def held(results, accepted, rerun \\ fn _result -> nil end) do
    Enum.map(results, fn result ->
      again = if result.status in [:failed, :blocked], do: fn _ -> nil end, else: rerun

      case Gatehouse.Memory.confirm(result, accepted, again) do
        :within ->
          result

        {:load, line} ->
          %{result | message: Enum.join(Enum.filter([result.message, line], & &1), "\n")}

        {:held, line} ->
          # `coding-loop/FR-1510`: the peak leads; report-only findings follow under a heading.
          reported =
            if result.message, do: "\nreport-only findings:\n" <> result.message, else: ""

          %{
            result
            | status: :failed,
              owner: :person,
              step: %{result.step | fix: {:person, "mix gatehouse.memory --write"}},
              message: line <> "; `mix gatehouse.memory --write` accepts it" <> reported
          }
      end
    end)
  end

  # gates/FR-024: a step over its memory bound runs once more after every
  # other step of the gate ended, with the arguments it ran with.
  defp alone(%Result{step: step, argv: argv}) do
    Mix.shell().info([
      :cyan,
      "==> #{step.name}: over its memory bound; running it once alone",
      :reset
    ])

    run = fn ->
      Config.with_scoped(:gate_step, step.name, fn -> raced(step, argv || step.args) end)
    end

    case Gatehouse.Capped.run(run, Gatehouse.Capped.cap(:step),
           sample: true,
           measure: Gatehouse.Capped.measure()
         ) do
      {:ok, _outcome, peak} -> %{peak: peak, load: Gatehouse.HeavyRun.Seat.loads().one}
      {:killed, peak} -> %{peak: peak, load: Gatehouse.HeavyRun.Seat.loads().one}
      {:over_ceiling, _text, _peak} -> nil
      {:exit, _reason} -> nil
    end
  end

  @doc """
  The paths that differ from where HEAD left the base (`Gatehouse.Base`),
  committed or not (`verification/FR-1172`), or `nil` when the diff cannot be
  read.
  """
  def changed do
    root = Config.root()

    case Gatehouse.Base.changes(root, Gatehouse.Base.ref(root)) do
      {:ok, changes} -> Enum.map(changes, &elem(&1, 1))
      _ -> nil
    end
  end

  @doc "The results as a table: step, result, seconds, peak memory and, for a step that did not pass, its fix or what it found."
  @spec summary([Result.t()]) :: String.t()
  def summary(results), do: summary_with(results, [])

  defp summary_with(results, opts) do
    logs = Keyword.get(opts, :logs, %{})
    width = results |> Enum.map(&String.length(&1.step.name)) |> Enum.max(fn -> 4 end)

    rows =
      Enum.map_join(results, "\n", fn result ->
        name = String.pad_trailing(result.step.name, width)
        status = String.pad_trailing(status_text(result), 26)

        seconds =
          :erlang.float_to_binary(result.seconds / 1, decimals: 1) |> String.pad_leading(6)

        # verification/FR-905: a peak read by the fallback sampler says so.
        peak =
          case {Gatehouse.Capped.mb(result.peak), Map.get(result.stats || %{}, "peak_by")} do
            {0, nil} -> ""
            {mb, nil} -> "#{mb} MB"
            {mb, by} -> "#{mb} MB #{by}"
          end

        String.trim_trailing(
          "  #{name}  #{status}#{seconds}#{String.pad_leading(peak, 9)}#{note(result)}#{deferred_text(result.stats)}"
        ) <>
          error_lines(result, logs, "    ", opts[:errors] == true)
      end)

    "#{rows}\n"
  end

  # `testing/FR-1322`: the error text a failed step returned, bounded to its
  # first lines, with the file that keeps the rest.
  defp error_lines(%Result{status: :failed, message: text} = result, logs, indent, true)
       when is_binary(text) and text != "" do
    {shown, left} = Gatehouse.StepLogs.bound(text)
    path = logs[result.step.name]

    tail =
      cond do
        left > 0 and path -> ["#{indent}... #{left} more lines in #{path}"]
        left > 0 -> ["#{indent}... #{left} more lines"]
        path -> ["#{indent}full output: #{path}"]
        true -> []
      end

    "\n" <> Enum.map_join(Enum.map(shown, &(indent <> &1)) ++ tail, "\n", & &1)
  end

  defp error_lines(_result, _logs, _indent, _errors?), do: ""

  defp status_text(%Result{status: :blocked, blocked_by: [red], kind: :cheap_red}),
    do: "not run: cheap red in #{red}"

  defp status_text(%Result{status: :blocked, blocked_by: by, kind: kind}),
    do: "skipped, #{Enum.join(by, ", ")} #{if kind, do: "environment", else: "failed"}"

  defp status_text(%Result{status: :environment, kind: :overload}), do: "ENVIRONMENT (overload)"

  defp status_text(%Result{status: :environment, kind: kind})
       when kind in [:load_red, :load_red_again],
       do: "ENVIRONMENT (load-red)"

  defp status_text(%Result{status: :environment}), do: "ENVIRONMENT"

  defp status_text(%Result{status: :unaffected}), do: "unaffected by the diff"
  defp status_text(%Result{status: :failed}), do: "FAILED"
  defp status_text(%Result{status: :ok}), do: "ok"

  defp status_text(%Result{status: :cached, key: key, message: nil}),
    do: "cached #{String.slice(key || "", 0, 12)}"

  defp status_text(%Result{status: :cached, key: key}),
    do: "cached #{String.slice(key || "", 0, 12)}, warned"

  defp status_text(%Result{status: :earlier, message: nil}), do: "passed earlier"
  defp status_text(%Result{status: :earlier}), do: "warned earlier"
  defp status_text(%Result{status: :warned}), do: "warned"
  defp status_text(%Result{status: :skipped}), do: "skipped"

  defp note(%Result{status: :failed, step: step, stats: stats}),
    do: "  " <> skipped_text(stats || %{}) <> fix_text(step.fix)

  defp note(%Result{status: :environment, kind: kind, message: message})
       when kind in [:tool, :overload, :load_red, :load_red_again],
       do: "  " <> first_line(message)

  defp note(%Result{status: :environment, kind: kind}),
    do: "  #{Gatehouse.Environment.label(kind)}: #{Gatehouse.Environment.fix(kind)}"

  defp note(%Result{message: message}) when is_binary(message), do: "  " <> first_line(message)
  defp note(_result), do: ""

  # testing/FR-2082: the lanes a test step left to the nightly.
  defp deferred_text(%{"deferred_lanes" => names}),
    do: "  deferred to the nightly: #{Enum.join(names, ", ")}"

  defp deferred_text(_stats), do: ""

  # testing/FR-1302: what a red test step did not start or rerun.
  defp skipped_text(%{"not_started" => started, "not_rerun" => rerun}),
    do: "#{started} items not started, #{rerun} failed tests not rerun; "

  defp skipped_text(_stats), do: ""

  defp first_line(text) do
    case String.split(text, "\n", trim: true) do
      [] -> ""
      [line] -> String.slice(line, 0, @note_width)
      [line | rest] -> "#{String.slice(line, 0, @note_width)} (+#{length(rest)} more)"
    end
  end

  @doc "A fix as text."
  def fix_text({:run, command}), do: "run `#{command}`"
  def fix_text({:command, command}), do: "run `#{command}`"
  def fix_text({:edit, text}), do: "edit #{text}"
  def fix_text({:person, command}), do: "a person runs `#{command}`"
  def fix_text(nil), do: "no fix declared"

  @doc """
  The steps of `gate` under the project's config. A keyword `gates:` runs
  its `preset:`'s steps (`Gatehouse.Preset.steps/2`), then the ones it lists
  under `gate`, minus each `skip:` (`testing/FR-1132`). Raises naming a step
  whose `load:` is neither `:sensitive` nor `:steady` (`testing/FR-1378`).
  """
  @spec steps(atom(), keyword()) :: [Step.t()]
  def steps(gate, config \\ Config.read()) do
    declared =
      case Keyword.get(config, :gates) do
        nil -> Gatehouse.Steps.build(Gatehouse.Steps.defaults(gate))
        module when is_atom(module) -> module.steps(gate)
        gates when is_list(gates) -> keyword_steps(gates, gate, config[:extensions] || [])
      end

    Enum.each(declared, &refuse_load/1)

    if gate in [:precommit, :prepush],
      do: declared ++ [dead_paths(config)],
      else: declared
  end

  defp refuse_load(%Step{load: load}) when load in [nil, :sensitive, :steady], do: :ok

  defp refuse_load(%Step{name: name, load: load}),
    do:
      raise(
        ArgumentError,
        "step #{name}: load: #{inspect(load)} is neither :sensitive nor :steady"
      )

  # The step reads the settings, the source of the gates module and of each
  # extension, the memory baseline, and every path by name alone
  # (`gates/FR-031`).
  defp dead_paths(config) do
    sources =
      for module <- List.wrap(config[:gates]) ++ List.wrap(config[:extensions]),
          is_atom(module) and not is_nil(module) and Code.ensure_loaded?(module),
          source = module.module_info(:compile)[:source],
          do: Path.relative_to(to_string(source), Config.root())

    memory = List.wrap(get_in(config, [:memory, :baseline]))

    %{
      Gatehouse.Steps.step(:dead_paths)
      | reads: [content: [".gatehouse.exs" | sources ++ memory], paths: ["**"]]
    }
  end

  defp keyword_steps(gates, gate, extensions) do
    skipped = skips(gates)

    preset =
      case Keyword.get(gates, :preset) do
        nil -> []
        name -> Gatehouse.Preset.steps(name, gate, extensions)
      end

    (preset ++ Keyword.get(gates, gate, []))
    |> Enum.uniq()
    |> Gatehouse.Steps.build()
    |> Enum.reject(&Map.has_key?(skipped, &1.name))
  end

  @doc """
  The `skip:` entries of a keyword `gates:`, each step name with its reason;
  raises naming an entry that gives no reason (`testing/FR-1132`).
  """
  @spec skips(keyword() | module() | nil) :: %{String.t() => String.t()}
  def skips(gates) when is_list(gates) do
    Map.new(Keyword.get(gates, :skip, []), fn
      {name, reason} when is_binary(reason) and reason != "" ->
        {to_string(name), reason}

      {name, _reason} ->
        raise ArgumentError, no_reason(name)

      name ->
        raise ArgumentError, no_reason(name)
    end)
  end

  def skips(_gates), do: %{}

  defp no_reason(name),
    do:
      "gates: skip #{inspect(name)} gives no reason; write {#{inspect(name)}, \"why it is skipped\"}"

  @doc "The configured `Gatehouse.Gate` module, or `nil` when `gates:` is a keyword."
  def module(config \\ Config.read()) do
    case Keyword.get(config, :gates) do
      module when is_atom(module) and module != nil ->
        Code.ensure_loaded(module)
        module

      _ ->
        nil
    end
  end

  @doc """
  `{:failed, text}` when a finding of `module` under `root` blocks
  (`Gatehouse.Finding.blocks?/2`), else `{:ok, text}`; the text lists the
  findings, so an advisory finding alone reads as `warned`.
  """
  @spec run_check(module(), Path.t()) :: {:ok | :failed, String.t()}
  def run_check(module, root) do
    findings = module.findings(root)
    text = Enum.map_join(findings, "\n", &("  " <> Gatehouse.Finding.describe(&1)))

    blocks? = Gatehouse.Check.blocking?(module)

    cond do
      findings == [] -> {:ok, ""}
      Enum.any?(findings, &Gatehouse.Finding.blocks?(&1, blocks?)) -> {:failed, text}
      true -> {:ok, text}
    end
  end

  @doc "Prints `run_check/2`'s text, raising with it when the check failed; a reported text is `{:warned, text}`."
  @spec check!(module(), Path.t()) :: :ok | {:warned, String.t()}
  def check!(module, root) do
    case run_check(module, root) do
      {:ok, ""} ->
        :ok

      {:ok, text} ->
        Mix.shell().info(text)
        {:warned, text}

      {:failed, text} ->
        Mix.raise(text)
    end
  end

  @doc "A report-only step's outcome over what it printed: `:ok` with no finding, else `{:warned, findings}`."
  @spec reported([String.t()]) :: :ok | {:warned, String.t()}
  def reported([]), do: :ok
  def reported(findings), do: {:warned, Enum.join(findings, "\n")}

  @doc "Runs the script at `path` under `root` with `args`, from `root`; prints its output, or raises with it on a non-zero exit."
  @spec script!(Path.t(), [String.t()], Path.t()) :: :ok
  def script!(path, args, root) do
    case System.cmd(Path.join(root, path), args, stderr_to_stdout: true, cd: root) do
      {output, 0} -> Mix.shell().info(output)
      {output, _status} -> Mix.raise(output)
    end
  end

  @doc """
  Runs `gate` and raises naming every failed and skipped step when any did
  not pass. `precommit` runs scoped by the diff unless `all: true`, and skips
  a step the diff reaches when its content key holds a pass; any other
  gate runs whole, skipping the steps its ledger records as passed on a tree
  this one cannot have changed for them and those passed on their content key
  (`run_with_ledger/3`; `all: true` reads no key),
  inside a test-closure snapshot when the project configures `tests:`. A
  `prepush` is a heavy run and waits its turn on the machine; any other gate
  is a light run and never waits on one (`testing/FR-935`). A prepush whose
  wait for its seat runs out (`GATEHOUSE_HEAVY_WAIT_MS`, `coding-loop/FR-012`)
  ends with one `heavy_run` environment result and exit 75.
  `base:` the ref the diff checks compare against, over `.gatehouse.exs`'s
  (`Gatehouse.Base`); `since:` a ref that scopes a whole gate's steps by the
  paths changed since it (`verification/FR-1180`); `on_result:` called with
  each result as it lands. A prepush that would wait for its seats first runs
  the cheap steps that need nothing outside the cheap stage, holding no
  seat; a red among them ends the run (`testing/FR-1318`). `all: true` also
  makes every step that skips a project on its input hash run every project
  (`Gatehouse.ProjectKey`, `testing/FR-1125`). It first marks for a rebuild
  each dependency build compiled against another lock entry below it
  (`Gatehouse.StaleDependents`). A SIGTERM halts it with 143 (`gates/FR-077`, `testing/FR-1278`).
  """
  def main(gate, config \\ Config.read(), opts \\ []) do
    if gate == :prepush, do: Gatehouse.PrepushGrant.refuse!("mix check")

    stoppable(gate, fn ->
      Gatehouse.ProjectKey.run_all(opts[:all], fn -> run_main(gate, config, opts) end)
    end)
  end

  @doc false
  @spec stoppable(atom() | String.t(), (-> result)) :: result when result: term()
  def stoppable(gate, fun) do
    {:ok, id} = System.trap_signal(:sigterm, fn -> stopped(gate) end)

    try do
      fun.()
    after
      System.untrap_signal(:sigterm, id)
    end
  end

  # `gates/FR-077`: the BEAM's own SIGTERM handler halts with 0, a pass for a
  # run whose steps never finished.
  defp stopped(gate) do
    IO.puts(
      :stderr,
      "#{gate}: stopped by SIGTERM before its last step, terminated #{phase()}; exiting 143"
    )

    System.halt(143)
  end

  defp phase do
    marks =
      for pid <- Process.list(),
          {:dictionary, dictionary} <- [Process.info(pid, :dictionary)],
          {key, value} <- dictionary,
          key in [:gatehouse_step, :gatehouse_waiting],
          do: {key, value}

    steps = for {:gatehouse_step, name} <- marks, do: name

    cond do
      steps != [] -> "while running #{steps |> Enum.sort() |> Enum.join(", ")}"
      List.keymember?(marks, :gatehouse_waiting, 0) -> "while waiting for the seat"
      true -> "between steps"
    end
  end

  defp run_main(gate, config, opts) do
    say_marked(Gatehouse.StaleDependents.mark(Config.root()))
    with_base = fn fun -> Gatehouse.Base.with_ref(opts[:base], fun) end
    Gatehouse.Reds.reset(Config.root())

    if gate == :prepush do
      opts = with_base.(fn -> before_seat(config, opts) end)

      Gatehouse.HeavyRun.hold(
        "mix prepush",
        fn -> with_base.(fn -> run_gate(gate, config, opts) end) end,
        root: Config.root(),
        ran_out: &ran_out(&1, opts)
      )
    else
      with_base.(fn -> run_gate(gate, config, opts) end)
    end
  end

  defp say_marked([]), do: :ok

  defp say_marked(dirs) do
    Mix.shell().info(
      "rebuilding #{length(dirs)} dependency builds compiled against an older lock: " <>
        Enum.map_join(dirs, ", ", &Path.relative_to(&1, Config.root()))
    )
  end

  # testing/FR-1318: the early stage, when the run would wait and a cheap red
  # stops it. Its passes go to the ledger the seat run reads; the opts it
  # returns carry the stage, so the seat run reads and says it once.
  defp before_seat(config, opts) do
    if Cheap.stops?(opts) and Gatehouse.HeavyRun.waits?() do
      root = Config.root()
      steps = steps(:prepush, config)
      {stage, priorities} = Cheap.plan(:prepush, root, steps)
      opts = Keyword.put(opts, :priorities, priorities)

      case Cheap.early(stage, waits(steps)) do
        [] -> :ok
        early -> early_stage(steps, early, config, root, opts)
      end

      Keyword.put(opts, :stage, stage)
    else
      opts
    end
  end

  defp early_stage(steps, early, config, root, opts) do
    started = System.monotonic_time(:millisecond)
    compile = DepsCompile.row(root)
    tree = tree_hash(root)
    on_result = Keyword.get(opts, :on_result, fn _result -> :ok end)
    tag = make_ref()
    Mix.shell().info("cheap stage before the seat: " <> Enum.join(early, ", "))
    Gatehouse.Budget.export_child_env()

    landed = fn result ->
      if result.status == :failed, do: send(self(), {tag, result.step.name})
      on_result.(result)
    end

    ran =
      run_with_ledger(Enum.filter(steps, &(&1.name in early)), ledger(:prepush, root),
        root: root,
        tree: tree,
        planner: Gatehouse.Planner.function(config),
        on_result: red_first(:prepush, root, {early, nil, fn _result -> false end}, landed),
        classify:
          &Gatehouse.Environment.classify(
            &1,
            [gate: :prepush, root: root] ++ Keyword.take(opts, [:free])
          ),
        priorities: opts[:priorities],
        cheap: early
      )

    with red when is_binary(red) <- first_red(tag) do
      by_name = Map.new(ran, &{&1.step.name, &1})

      results =
        Enum.map(steps, fn step ->
          Map.get_lazy(by_name, step.name, fn ->
            result = not_run(step, red)
            on_result.(result)
            result
          end)
        end)

      close(:prepush, root, results, {started, tree, compile}, on_result, opts[:publish])
    end
  end

  defp first_red(tag, reds \\ []) do
    receive do
      {^tag, name} -> first_red(tag, [name | reds])
    after
      0 -> List.last(reds)
    end
  end

  defp ran_out(message, opts) do
    step = %Step{name: "heavy_run", run: fn _ -> :ok end, fix: nil}
    result = %Result{step: step, status: :environment, kind: :heavy_run, message: message}
    Keyword.get(opts, :on_result, fn _result -> :ok end).(result)
    report("prepush", [result])
  end

  defp run_gate(:precommit, config, opts) do
    if why = Gatehouse.Base.disagreement(Config.root()),
      do: Mix.raise("precommit refused before its first step: " <> why)

    tree = if !opts[:all] and !opts[:base], do: tree_hash(Config.root())

    case tree && Gatehouse.Verdicts.fetch(Config.root(), tree, "precommit") do
      %{"status" => "ok"} = verdict ->
        if Config.env("GATEHOUSE_PRECOMMIT_JOB"),
          do: record_pass(Config.root(), tree, verdict["selected"])

        Mix.shell().info(
          "precommit: passed on tree #{String.slice(tree, 0, 12)}, nothing to rerun"
        )

      _ ->
        run_steps(:precommit, config, opts)
    end
  end

  # A recorded verdict is judged against the mirror's base, after a fetch
  # no older than ten minutes (`testing/FR-1234`); a behind base is refreshed
  # when the unit names how (`testing/FR-1316`). The mirror is scoped to
  # this run, so a second run on the node keeps its own.
  defp run_gate(:prepush, config, opts) do
    case Gatehouse.Base.mirror(Config.root(), Gatehouse.BaseRefresh.mirror_opts()) do
      {:behind, _local, _up, message} ->
        Gatehouse.BaseRefresh.behind(Config.root(), message, opts)

      {:error, message} ->
        Gatehouse.BaseRefresh.refuse!(message)

      {:ok, nil} ->
        Config.with_scoped(:base_mirror, :none, fn -> run_steps(:prepush, config, opts) end)

      {:ok, mirror} ->
        Gatehouse.Base.with_ref(mirror.ref, fn ->
          Config.with_scoped(:base_mirror, mirror, fn -> run_steps(:prepush, config, opts) end)
        end)
    end
  end

  defp run_gate(gate, config, opts), do: run_steps(gate, config, opts)

  defp run_steps(gate, config, opts),
    do: Gatehouse.GateRuns.hold(Config.root(), gate, fn -> run_recorded(gate, config, opts) end)

  defp run_recorded(gate, config, opts) do
    started = System.monotonic_time(:millisecond)
    root = Config.root()
    compile = DepsCompile.row(root)
    free = Keyword.take(opts, [:free])
    steps = steps(gate, config)

    refuse_below_floor(
      gate,
      [root: root, steps: steps] ++ free ++ Keyword.take(opts, [:preflight])
    )

    say_base(root)

    {stage, priorities} =
      if opts[:stage],
        do: {opts[:stage], opts[:priorities] || %{}},
        else: Cheap.plan(gate, root, steps)

    cheap = Cheap.stop(stage, opts)
    fast_red = Cheap.fast_red(gate, opts)
    Gatehouse.Budget.export_child_env()
    start = clean_head(root)
    tree = tree_hash(root)
    checked = if gate == :precommit, do: tree
    if gate == :precommit, do: Gatehouse.Tests.Affected.clear_selection(root)
    overload = Overload.start(root, gate)
    over? = &Overload.over?(overload, &1)

    step_opts =
      [
        priorities: priorities,
        tree: tree,
        changed: since(gate, root, opts[:since]),
        planner: Gatehouse.Planner.function(config),
        on_result:
          Overload.watch(
            overload,
            red_first(
              gate,
              root,
              {cheap, fast_red, over?},
              Keyword.get(opts, :on_result, fn _result -> :ok end)
            )
          ),
        classify: &Gatehouse.Environment.classify(&1, [gate: gate, root: root] ++ free),
        cheap: cheap,
        fast_red: fast_red,
        overload: over?,
        busy: &Overload.busy?(overload, &1)
      ] ++ Gatehouse.Warns.option(gate, root, opts[:today])

    module = module(config)

    open = if gate == :prepush, do: &FailFast.with_open(root, gate, &1), else: & &1.()

    run = fn steps ->
      run = gate_run(gate, config, steps, root, step_opts, opts)

      results =
        open.(fn ->
          if module && function_exported?(module, :wrap, 2),
            do: module.wrap(gate, run),
            else: run.()
        end)

      Overload.apply(results, overload, root)
    end

    results =
      try do
        steps |> run.() |> run_held_back(run)
      after
        Overload.stop(overload)
      end

    green? =
      gate != :precommit and
        Enum.all?(results, &green_result?/1)

    if green?, do: File.rm(ledger(gate, root))

    results =
      close(
        gate,
        root,
        results,
        {started, tree, compile},
        Keyword.get(opts, :on_result, fn _result -> :ok end),
        opts[:publish]
      )

    if gate == :precommit, do: record_tree_pass(root, checked)

    if gate == :precommit and
         Enum.all?(results, &green_result?/1),
       do: Mix.shell().info(pass_line(gate, root))

    if green? and gate == :prepush, do: say_pass(gate, step_opts[:changed], opts, start, root)
  end

  # A result that lets its gate pass: anything but a red, a block or the
  # environment, an overload red that reran green aside (`testing/FR-1349`).
  defp green_result?(result),
    do: Overload.passed?(result) or result.status not in [:failed, :blocked, :environment]

  # An overload red that reran green passes its gate (`testing/FR-1349`), so
  # the steps that only it held back run then.
  defp run_held_back(results, run) do
    case Overload.held_back(results) do
      [] ->
        Overload.narrow(results)

      held ->
        red = for result <- results, Overload.passed?(result), do: result.step.name

        Mix.shell().info(
          "==> held back by #{Enum.join(red, ", ")}, which passed its rerun: " <>
            Enum.map_join(held, ", ", & &1.name)
        )

        ran = Map.new(run.(held), &{&1.step.name, &1})
        results |> Enum.map(&Map.get(ran, &1.step.name, &1)) |> Overload.narrow()
    end
  end

  # ⚠️ A result the hold turned red lands once more, so a reader of the results as they
  # land sees the verdict last (`gates/FR-035`).
  defp close(gate, root, results, {started, tree, compile}, on_result, publish) do
    Gatehouse.Memory.record(root, results)
    held = held(results, Gatehouse.Memory.accepted(root), &alone/1)
    for {before, now} <- Enum.zip(results, held), before.status != now.status, do: on_result.(now)
    results = held

    seconds = (System.monotonic_time(:millisecond) - started) / 1000
    selected = if gate == :precommit, do: Gatehouse.Tests.Affected.selected(root)

    Gatehouse.Catches.record(root, Atom.to_string(gate), [compile | results],
      seconds: seconds,
      tree: tree,
      selected: selected
    )

    Gatehouse.Lessons.record(root, results)
    publish_verdict(publish, root, results, tree)
    report(Atom.to_string(gate), [compile | results])
    results
  end

  # testing/FR-2078: the verdict on the tree, red or green, pushed for the seats' clients.
  defp publish_verdict(nil, _root, _results, _tree), do: :ok
  defp publish_verdict(_remote, _root, _results, nil), do: :ok

  defp publish_verdict(remote, root, results, tree) do
    if graded?(results), do: publish_graded(remote, root, results, tree)
  end

  @doc false
  def graded?([]), do: false

  def graded?(results) do
    Enum.all?(results, &(green_result?(&1) and &1.status != :skipped)) or
      (Enum.any?(results, &(&1.status == :failed and is_binary(&1.message) and &1.message != "")) and
         not Enum.any?(results, &(&1.status == :environment and not green_result?(&1))))
  end

  defp publish_graded(remote, root, results, tree) do
    passed? = &(green_result?(&1) and &1.status != :skipped)
    verdict = Gatehouse.Verdict.build(results, tree, passed?: passed?, commit: clean_head(root))

    case Gatehouse.Verdict.publish(root, remote, verdict) do
      :ok ->
        Mix.shell().info(
          "prepush: verdict #{verdict["status"]} published to #{remote} as #{Gatehouse.Verdict.ref(tree)}"
        )

      {:error, why} ->
        Mix.shell().error("prepush: verdict not published to #{remote}: #{why}")
    end
  end

  # A failing step is said and recorded as it ends, not at the summary
  # (`testing/FR-1238`); its findings were printed by the step runner.
  defp red_first(gate, root, {cheap, fast_red, over?}, on_result) do
    fn result ->
      if result.status == :failed do
        rest =
          cond do
            over?.(result) ->
              "an overload red: it reruns once and the gate goes on"

            result.step.name in cheap or Cheap.fast?(result, fast_red) ->
              "a cheap red: the cheap steps finish and no other step runs"

            true ->
              FailFast.trip("step #{result.step.name}")
              "the gate goes on"
          end

        Mix.shell().error(
          "red: #{result.step.name} failed after #{Float.round(result.seconds / 1, 1)}s; #{rest}"
        )

        Gatehouse.Reds.record(root, result)

        with {:error, line} <- Gatehouse.Catches.step_red(root, gate, result),
             do: Mix.shell().error(line)
      end

      on_result.(result)
    end
  end

  # The inputs a prepush needs, named in seconds before its first step
  # (`testing/FR-1236`).
  defp preflight(:prepush, root, opts) do
    case Gatehouse.Preflight.run([root: root, gate: :prepush] ++ opts) do
      {:ok, line} ->
        Mix.shell().info(line)

      {:gaps, lines} ->
        Mix.shell().error(Enum.join(lines, "\n"))
        exit({:shutdown, @tempfail})
    end
  end

  defp preflight(_gate, _root, _opts), do: :ok

  defp refuse_below_floor(gate, opts) do
    with {:environment, _kind, line} <- Gatehouse.Disk.check(gate, opts) do
      Mix.shell().error(line)
      exit({:shutdown, @tempfail})
    end

    preflight(
      gate,
      opts[:root],
      Keyword.take(opts, [:free, :steps]) ++ Keyword.get(opts, :preflight, [])
    )
  end

  defp gate_run(:precommit, _config, steps, root, step_opts, opts) do
    fn ->
      case {step_opts[:changed], scope(:precommit, opts)} do
        {since, _scope} when is_list(since) -> run(steps, step_opts)
        {nil, nil} -> run(steps, [changed: nil] ++ step_opts)
        {nil, changed} -> run(steps, [changed: changed] ++ precommit_keys(steps, root, step_opts))
      end
    end
  end

  defp gate_run(gate, config, steps, root, step_opts, opts) do
    ledger_opts = [root: root, all: opts[:all] == true] ++ step_opts
    run = fn -> run_with_ledger(steps, ledger(gate, root), ledger_opts) end

    if Keyword.has_key?(config, :tests),
      do: fn -> Gatehouse.Tests.Affected.around(gate, root, run) end,
      else: run
  end

  defp say_recorded(gate, start, :recorded),
    do: Mix.shell().info("#{gate}: recorded this pass on #{start}; a push of it runs no suite")

  defp say_recorded(gate, _start, {:dirty, _}),
    do:
      Mix.shell().info(
        "#{gate}: no pass recorded, since a tracked file differs from the commit or HEAD moved during the run; commit, then run `mix #{gate}` again before pushing"
      )

  # A green precommit is a verdict on the tree it checked (`testing/FR-1113`),
  # kept only when the working tree is that tree again after the run.
  @doc false
  @spec record_tree_pass(Path.t(), String.t() | nil) :: :ok
  def record_tree_pass(root, checked) do
    if checked != nil and tree_hash(root) == checked,
      do: record_pass(root, checked, Gatehouse.Tests.Affected.selected(root))

    :ok
  end

  @doc false
  # testing/FR-1594: `selected` is the run's `N/M`, kept on the record when known.
  @spec record_pass(Path.t(), String.t(), String.t() | nil) :: :ok
  def record_pass(root, tree, selected \\ nil) do
    {base, source} = Gatehouse.Base.resolve(root)

    record = %{
      tree: tree,
      gate: "precommit",
      status: "ok",
      base: base,
      base_source: Gatehouse.Base.source_label(source)
    }

    record = Gatehouse.Quiet.Precommit.tag(root, record)

    Gatehouse.Verdicts.record(
      root,
      if(selected, do: Map.put(record, :selected, selected), else: record)
    )

    :ok
  end

  # The base a run compares against and where it came from, once per run,
  # with a warning when an override differs from the repository's setting
  # (`testing/FR-1215`).
  defp say_base(root) do
    Mix.shell().info(Gatehouse.Base.describe(root))
    if lines = Gatehouse.LinesPerTask.describe(root), do: Mix.shell().info("lines: " <> lines)

    if warning = Gatehouse.Base.override_warning(root),
      do: Mix.shell().error(warning)
  end

  @doc false
  def scope(:precommit, opts), do: if(!opts[:all], do: :diff)
  def scope(_gate, _opts), do: nil

  defp say_pass(gate, nil, _opts, start, root) do
    Mix.shell().info(pass_line(gate, root))
    say_recorded(gate, start, record_commit(gate, start, root))
  end

  defp say_pass(gate, _changed, opts, _start, root) do
    Mix.shell().info(pass_line(gate, root))
    Mix.shell().info("#{gate}: passed since #{opts[:since]}; no pass recorded")
  end

  defp since(_gate, _root, nil), do: nil

  defp since(_gate, root, ref) do
    case since_paths(root, ref) do
      {:ok, paths} ->
        Mix.shell().info("since #{ref}: #{length(paths)} changed paths scope the steps")
        paths

      {:whole, why} ->
        Mix.shell().info("since #{ref}: every step runs whole, #{why}")
        nil
    end
  end

  defp since_paths(root, ref) do
    settings = Gatehouse.Tests.Settings.get(root)

    with {sha, 0} <- git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]),
         {_, 0} <- git(root, ["merge-base", "--is-ancestor", String.trim(sha), "HEAD"]),
         {:ok, changes} <- Gatehouse.Base.changes(root, String.trim(sha)) do
      paths = Enum.map(changes, &elem(&1, 1))

      case Enum.find(paths, &Gatehouse.Tests.Settings.whole?(settings, &1)) do
        nil -> {:ok, paths}
        path -> {:whole, "#{path} changed"}
      end
    else
      {:error, message} -> {:whole, message}
      {_output, _code} -> {:whole, "#{ref} is no ancestor of HEAD"}
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  # Appends `gate<TAB>commit<TAB>tree` to `gate`'s ledger when `start`, the
  # commit the run started on, is still HEAD and no tracked file differs
  # from it (`testing/FR-940`); `{:dirty, start}` otherwise.
  @doc false
  @spec record_commit(atom() | String.t(), String.t() | nil, Path.t()) ::
          :recorded | {:dirty, String.t() | nil}
  def record_commit(gate, start, root \\ Config.root()),
    do: record_commit(gate, start, root, :local)

  @doc false
  def record_commit(gate, start, root, source) when source in [:local, :remote] do
    if start != nil and clean_head(root) == start do
      {tree, 0} = System.cmd("git", ["rev-parse", start <> "^{tree}"], cd: root)
      File.mkdir_p!(Path.dirname(ledger(gate, root)))
      tree = String.trim(tree)
      File.write!(ledger(gate, root), "#{gate}\t#{start}\t#{tree}\n", [:append])

      if source == :local and to_string(gate) == "prepush" do
        Gatehouse.Verdicts.record(root, %{
          gate: "prepush",
          tree: tree,
          commit: start,
          status: "ok"
        })
      end

      :recorded
    else
      {:dirty, start}
    end
  end

  @doc false
  @spec clean_head(Path.t()) :: String.t() | nil
  def clean_head(root) do
    with {"", 0} <- System.cmd("git", ~w(status --porcelain --untracked-files=no), cd: root),
         {head, 0} <- System.cmd("git", ~w(rev-parse HEAD), cd: root) do
      String.trim(head)
    else
      _ -> nil
    end
  end

  # Whether `gate`'s ledger under `root` records a full pass on a clean tree
  # at `commit` (`testing/FR-940`); `mix gatehouse.passed` reads it.
  @doc false
  @spec passed?(atom() | String.t(), String.t(), Path.t()) :: boolean()
  def passed?(gate, commit, root \\ Config.root()) do
    with {sha, 0} <-
           git(root, ["rev-parse", "--verify", "--end-of-options", commit <> "^{commit}"]),
         sha = String.trim(sha),
         {out, 0} <- git(root, ["rev-parse", "--verify", sha <> "^{tree}"]) do
      tree = String.trim(out)
      name = to_string(gate)

      match?(%{"status" => "ok"}, Gatehouse.Verdicts.fetch(root, tree, name)) or
        ledger_pass?(ledger(gate, root), name, sha, tree)
    else
      _ -> false
    end
  end

  defp ledger_pass?(path, gate, commit, tree) do
    case File.read(path) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.any?(fn row ->
          case String.split(row, "\t", parts: 4) do
            [^gate, ^commit] -> true
            [^gate, _, ^tree | _] -> true
            _ -> false
          end
        end)

      _ ->
        false
    end
  end

  @doc "The steps of `gate` passed since its last fully green run, which a rerun skips."
  def ledger(gate, root \\ Config.root()), do: Path.join(root, "_build/#{gate}.passed")

  @doc """
  Runs `steps` as `run/2` does, reporting `:earlier` each step `ledger`
  records as passed on a tree this one cannot have changed for it, and
  appending `name<TAB>tree<TAB>inputs<TAB>warning` for each step that passes
  or warns (`verification/FR-061`, `testing/FR-923`). A row counts only under
  the step's current `inputs`, and a warned row keeps its finding in the
  summary. `root:` the repository whose tree is hashed; `tree:` that hash,
  when the caller took it already (`verification/FR-1184`); `changed:`,
  `planner:`, `on_result:` and `before_step:` as for `run/2`.

  A step with `paths:` the ledger does not skip is skipped on its content key
  when another worktree recorded a pass under it, and each pass or warning
  records its key (`testing/FR-1186`). `all: true` neither reads nor
  records a key, and a step it fails whose key held a pass is a key miss: the
  key is dropped and the failure's message begins `key miss` (`testing/FR-1187`).
  """
  @spec run_with_ledger([Step.t()], Path.t(), keyword()) :: [Result.t()]
  def run_with_ledger(steps, ledger, opts \\ []) do
    root = Keyword.get(opts, :root, Config.root())
    planner = Keyword.get(opts, :planner, &Gatehouse.Planner.Whole.plan/2)
    tree = Keyword.get_lazy(opts, :tree, fn -> tree_hash(root) end)
    recorded = read_ledger(ledger)
    inputs = Map.new(steps, &{&1.name, inputs(&1)})
    keys = Gatehouse.StepKey.keys(steps, inputs, root, tree: tree, mode: key_mode(opts[:changed]))
    live = if opts[:all], do: %{}, else: keys
    store = if keys != %{}, do: Gatehouse.StepKey.store(root)
    on_tree = &passed_earlier(&1, recorded, inputs[&1.name], tree, root, planner)
    on_key = &on_key(store, live[&1.name])
    passed = &(on_tree.(&1) || on_key.(&1))
    say_earlier(ledger, Enum.count(steps, on_tree), "on this tree")
    say_earlier(ledger, Enum.count(steps, &(!on_tree.(&1) and on_key.(&1))), "on their inputs")
    File.mkdir_p!(Path.dirname(ledger))

    on_result = Keyword.get(opts, :on_result, fn _result -> :ok end)

    steps
    |> run(
      priorities: opts[:priorities] || %{},
      changed: Keyword.get(opts, :changed),
      planner: planner,
      passed: passed,
      before_step: Keyword.get(opts, :before_step, fn _step -> :ok end),
      classify: Keyword.get(opts, :classify, fn _message -> nil end),
      cheap: Keyword.get(opts, :cheap, []),
      fast_red: Keyword.get(opts, :fast_red),
      overload: Keyword.get(opts, :overload, fn _result -> false end),
      busy: Keyword.get(opts, :busy, fn _since -> false end),
      warns: Keyword.get(opts, :warns),
      on_result: fn result ->
        record(ledger, result, tree, inputs)
        record_key(store, live[result.step.name], result)
        on_result.(result)
      end
    )
    |> Enum.map(&if(opts[:all], do: key_miss(&1, store, keys[&1.step.name]), else: &1))
  end

  defp say_earlier(_ledger, 0, _where), do: :ok

  defp say_earlier(ledger, count, where),
    do:
      Mix.shell().info(
        "#{Path.basename(ledger, ".passed")}: #{count} steps passed earlier #{where}, skipped"
      )

  defp on_key(_store, nil), do: false

  defp on_key(store, key) do
    case Gatehouse.StepKey.recorded(store, key) do
      {:ok, warning} -> {:key, key, warning}
      :none -> false
    end
  end

  defp record_key(store, key, %Result{status: status} = result)
       when is_binary(key) and status in [:ok, :warned],
       do: Gatehouse.StepKey.record(store, key, result.message)

  defp record_key(_store, _key, _result), do: :ok

  # The step options of a diff-scoped precommit: a step the diff reaches is
  # skipped on its recorded content key and records the key of its pass; a
  # step the diff leaves unaffected is not looked up (`testing/FR-1186/S5`).
  defp precommit_keys(steps, root, step_opts) do
    planner = Keyword.get(step_opts, :planner, &Gatehouse.Planner.Whole.plan/2)
    on_result = Keyword.get(step_opts, :on_result, fn _result -> :ok end)
    changed = changed()

    reached =
      Enum.reject(steps, fn step ->
        Gatehouse.Planner.scoped?(step) and is_list(changed) and
          Gatehouse.Planner.plan(step, changed, planner) == :skip
      end)

    keys =
      Gatehouse.StepKey.keys(reached, Map.new(reached, &{&1.name, inputs(&1)}), root,
        tree: Keyword.get_lazy(step_opts, :tree, fn -> tree_hash(root) end),
        mode: "diff"
      )

    store = if keys != %{}, do: Gatehouse.StepKey.store(root)

    [
      passed: &on_key(store, keys[&1.name]),
      on_result: fn result ->
        record_key(store, keys[result.step.name], result)
        on_result.(result)
      end
    ] ++ step_opts
  end

  # The scope a diff-scoped step's key is under (`testing/FR-1345`): a
  # whole run, or the changed paths it was given.
  defp key_mode(nil), do: "whole"
  defp key_mode(:diff), do: "diff"

  defp key_mode(changed) when is_list(changed),
    do: "paths " <> Base.encode16(:crypto.hash(:sha256, Enum.join(Enum.sort(changed), <<0>>)))

  defp key_miss(%Result{status: :failed, step: step} = result, store, key) when is_binary(key) do
    case Gatehouse.StepKey.recorded(store, key) do
      {:ok, _warning} ->
        Gatehouse.StepKey.drop(store, key)

        line =
          "key miss: #{step.name} failed on key #{String.slice(key, 0, 12)}, which held a pass"

        Mix.shell().error("#{line}; its paths: leave out a file it reads, and the key is dropped")
        %{result | message: Enum.join(Enum.reject([line, result.message], &is_nil/1), "; ")}

      :none ->
        result
    end
  end

  defp key_miss(result, _store, _key), do: result

  defp record(ledger, %Result{status: status, step: %Step{name: name}} = result, tree, inputs)
       when status in [:ok, :warned] and name != @compile_step and tree != nil,
       do: record_pass(ledger, name, tree, inputs[name], result.message)

  defp record(_ledger, _result, _tree, _inputs), do: :ok

  @doc """
  The hash of the working tree at `root`, tracked and untracked files and
  no ignored ones, written through a copy of the index so the real one is
  untouched; `nil` when git cannot write it.
  """
  def tree_hash(root \\ Config.root()) do
    with {index, 0} <-
           System.cmd("git", ~w(rev-parse --path-format=absolute --git-path index), cd: root) do
      copy =
        Gatehouse.TempPath.path("gates-index")

      try do
        if File.exists?(String.trim(index)), do: File.cp!(String.trim(index), copy)
        env = [{"GIT_INDEX_FILE", copy}]

        with {_, 0} <- System.cmd("git", ~w(add -A), cd: root, env: env, stderr_to_stdout: true),
             {tree, 0} <- System.cmd("git", ["write-tree"], cd: root, env: env) do
          String.trim(tree)
        else
          _ -> nil
        end
      after
        File.rm(copy)
      end
    else
      _ -> nil
    end
  end

  # A step judged per actor counts a row or a key only for the actor it
  # was judged for (`testing/FR-1343`).
  defp inputs(%Step{actor: true} = step) do
    with text when is_binary(text) <- inputs(%{step | actor: false}),
         do: text <> " actor " <> (Gatehouse.Config.env("GATEHOUSE_ACTOR") || "")
  end

  defp inputs(%Step{inputs: nil}), do: ""
  defp inputs(%Step{inputs: inputs}), do: inputs.()

  defp record_pass(_ledger, _name, _tree, nil, _message), do: :ok

  defp record_pass(ledger, name, tree, inputs, message) do
    warning = String.replace(message || "", ~r/\s*[\n\t]\s*/, " ")
    row = Enum.join([name, tree, inputs, warning], "\t") |> String.trim_trailing("\t")
    File.write!(ledger, row <> "\n", [:append])
  end

  defp read_ledger(ledger) do
    case File.read(ledger) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [name, tree | rest] <- [String.split(line, "\t")],
            name != @compile_step and tree != "" do
          {name, %{tree: tree, inputs: Enum.at(rest, 0, ""), warning: Enum.at(rest, 1)}}
        end
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

      {:error, _} ->
        %{}
    end
  end

  defp passed_earlier(%Step{}, _recorded, nil, _tree, _root, _planner), do: false
  defp passed_earlier(%Step{}, _recorded, _inputs, nil, _root, _planner), do: false

  defp passed_earlier(%Step{name: name} = step, recorded, inputs, tree, root, planner) do
    rows = recorded |> Map.get(name, []) |> Enum.filter(&(&1.inputs == inputs))

    row =
      Enum.find(rows, &(&1.tree == tree)) ||
        (Gatehouse.Planner.scoped?(step) &&
           Enum.find(rows, &unaffected?(step, &1.tree, tree, root, planner)))

    row && (row.warning || true)
  end

  defp unaffected?(step, from, to, root, planner) do
    case System.cmd("git", ["diff", "--name-only", from, to], cd: root, stderr_to_stdout: true) do
      {out, 0} ->
        Gatehouse.Planner.plan(step, String.split(out, "\n", trim: true), planner) == :skip

      _ ->
        false
    end
  end

  @doc """
  Prints the summary of `results`; raises when a step failed or was blocked,
  and exits 75 when a step ended `environment`, after printing the failures
  as well (`testing/FR-1059`); else `{:warned, names}` when a step warned, or
  `:ok`.
  """
  @spec report(String.t(), [Result.t()]) :: :ok | {:warned, String.t()}
  def report(gate, results) do
    results = Enum.map(results, &printable/1)
    bad = Enum.filter(results, &(&1.status in [:failed, :blocked]))

    logs =
      if gate == "prepush",
        do:
          Gatehouse.StepLogs.write(
            Config.root(),
            Config.override(:step_run_id) || Gatehouse.StepLogs.run_id(),
            results
          ),
        else: %{}

    environmental =
      Enum.filter(results, &(&1.status == :environment and not Overload.passed?(&1)))

    for %Result{status: :failed, message: message, step: step} <- bad,
        message,
        do: Mix.shell().error("\n#{step.name} failed:\n#{message}")

    Mix.shell().info("\n#{gate}:\n" <> summary_with(results, logs: logs, errors: true))
    closing_block(results, logs)

    for %Result{kind: kind, step: step} <- environmental,
        do:
          Mix.shell().error(
            "environment: #{Gatehouse.Environment.label(kind)} in #{step.name}; " <>
              Gatehouse.Environment.fix(kind)
          )

    if bad != [] do
      auto = results |> fix_plan() |> elem(0)

      hint =
        if auto == [],
          do: "",
          else: "\n`mix fix` runs #{length(auto)} of the fixes: #{Enum.join(auto, "; ")}"

      message =
        "#{gate}: #{Enum.count(bad, &(&1.status == :failed))} failed, " <>
          "#{Enum.count(bad, &(&1.status == :blocked))} skipped: " <>
          Enum.map_join(bad, ", ", & &1.step.name) <> hint

      if environmental == [], do: Mix.raise(message), else: Mix.shell().error(message)
    end

    if environmental != [], do: exit({:shutdown, @tempfail})

    results
    |> Enum.filter(&(&1.status == :warned or (&1.status in [:earlier, :cached] and &1.message)))
    |> Enum.map(& &1.step.name)
    |> case do
      [] -> :ok
      names -> {:warned, Enum.join(names, ", ")}
    end
  end

  # `testing/FR-1322`: after the summary, the error text of each failed step
  # again, since the summary of a long run scrolls its first lines away.
  defp closing_block(results, logs) do
    failed =
      for %Result{status: :failed, message: text} = r <- results,
          is_binary(text) and text != "",
          do: r

    if failed != [] do
      body =
        Enum.map_join(failed, "\n", fn r ->
          "  #{r.step.name}:" <> error_lines(r, logs, "    ", true)
        end)

      Mix.shell().error("\nfailed steps:\n" <> body)
    end
  end

  @doc """
  `{commands, manual}`: the `{:run, command}` fixes of the failed steps, in
  order and once each, and the other failed steps with their fixes.
  """
  @spec fix_plan([Result.t()]) :: {[String.t()], [{String.t(), Step.fix()}]}
  def fix_plan(results) do
    failed = Enum.filter(results, &(&1.status == :failed))

    commands =
      for %Result{step: %Step{fix: {:run, command}}} <- failed, uniq: true, do: command

    manual =
      for %Result{step: %Step{fix: fix, name: name}} <- failed,
          not match?({:run, _}, fix),
          do: {name, fix}

    {commands, manual}
  end

  @doc """
  `mix gatehouse.fix`: runs `precommit`'s steps scoped by the diff, then the
  project's own repairs (`c:Gatehouse.Gate.fixes/1`) and the mechanical fix
  of every step that failed. `--dry-run` prints the commands instead.
  """
  def fix(argv, config \\ Config.read()) do
    results =
      run(steps(:precommit, config),
        changed: :diff,
        planner: Gatehouse.Planner.function(config)
      )

    Mix.shell().info("\nprecommit:\n" <> summary(results))
    module = module(config)

    if ("--dry-run" not in argv and module) && function_exported?(module, :fixes, 1),
      do: module.fixes(argv)

    run_shipped(shipped_fixes(config), "--dry-run" in argv)

    with {:error, failed} <- apply_fixes(results, dry_run: "--dry-run" in argv) do
      Mix.raise("fix: these failed:\n  " <> Enum.join(failed, "\n  "))
    end
  end

  @doc """
  The Mix tasks the dependencies of a project under the product preset ship
  as fixes, each app's `:gatehouse_fixes` (`verification/FR-1245`).
  """
  @spec shipped_fixes(keyword(), [atom()] | nil) :: [String.t()]
  def shipped_fixes(config, apps \\ nil) do
    gates = Keyword.get(config, :gates)

    if is_list(gates) and Keyword.get(gates, :preset) == :product do
      for app <- apps || Map.keys(Mix.Project.deps_paths()),
          Application.load(app) in [:ok, {:error, {:already_loaded, app}}],
          task <- Application.get_env(app, :gatehouse_fixes, []),
          uniq: true,
          do: task
    else
      []
    end
  end

  # A fix that fails leaves its finding for the steps to name.
  defp run_shipped(tasks, dry?) do
    for task <- tasks do
      if dry?,
        do: Mix.shell().info("would run: mix " <> task),
        else: rerun_in(["mix", task], [{"MIX_ENV", to_string(Mix.env())}])
    end
  end

  # The environment a gate task run by name reruns in: the one `project`'s `cli/0` prefers
  # for `precommit` when it is not `current`, else `nil`.
  # ⚠️ By name the task takes `dev`, where `deps.unlock --unused` drops the test-only locks
  # and test-only config, such as a workspace's fixture product, is missing.
  @doc false
  @spec gate_env(module() | nil, atom()) :: atom() | nil
  def gate_env(project, current) do
    declared = declared_env(project)
    if declared not in [nil, current], do: declared
  end

  defp declared_env(project) do
    if project && Code.ensure_loaded?(project) && function_exported?(project, :cli, 0),
      do: project.cli()[:preferred_envs][:precommit]
  end

  # `result_line: true` keeps stdout to the rerun's last line, its result; the
  # rest, the gate environment's compile output included, goes to stderr. Each rerun
  # records its environment in `<git common dir>/gatehouse/gate_env`, from which the commit
  # hook starts its guards with `GATEHOUSE_GATE_ENV_GUESS` set; a guess `cli/0` does not
  # declare reruns in the environment the task takes by name (`testing/FR-2171`).
  # ⚠️ A rerun never reruns: a `mix` on PATH that starts the task in another environment
  # than asked would otherwise start it again without end, one VM a level.
  @doc false
  @spec in_gate_env(String.t(), [String.t()], (-> term()), keyword()) :: term()
  def in_gate_env(task, args, run, opts \\ []) do
    guessed = Config.env("GATEHOUSE_GATE_ENV_GUESS") not in [nil, ""]
    rerun = Config.env("GATEHOUSE_GATE_ENV_RERUN") not in [nil, ""]
    Enum.each(~w(GATEHOUSE_GATE_ENV_GUESS GATEHOUSE_GATE_ENV_RERUN), &System.delete_env/1)
    declared = declared_env(Mix.Project.get())
    here = declared == Mix.env() or (declared == nil and not guessed)

    if rerun and not here,
      do:
        IO.puts(
          :stderr,
          "#{task}: the rerun got MIX_ENV=#{Mix.env()}, not #{declared}; it runs here"
        )

    if here or rerun do
      run.()
    else
      record_gate_env(declared)
      env = [{"MIX_ENV", declared && to_string(declared)}, {"GATEHOUSE_GATE_ENV_RERUN", "1"}]

      status =
        if opts[:result_line],
          do: rerun_result_line(task, args, env),
          else: rerun_in(["mix", task | args], env)

      if status != 0, do: exit({:shutdown, status})
    end
  end

  defp record_gate_env(env) do
    with path when is_binary(path) <- Gatehouse.Verdicts.path(Config.root()),
         file = Path.join(Path.dirname(path), "gate_env"),
         false <- File.read(file) == {:ok, "#{env}\n"} do
      if env,
        do: File.mkdir_p(Path.dirname(file)) == :ok and File.write(file, "#{env}\n"),
        else: File.rm(file)
    end
  end

  # ⚠️ `command` runs as its argv, never through a shell, so an argument with a space stays
  # one (`testing/FR-1349`).
  @doc false
  @spec rerun_in([String.t()], [{String.t(), String.t() | nil}]) :: non_neg_integer()
  def rerun_in([executable | args], env) do
    path = System.find_executable(executable) || executable
    {_out, status} = System.cmd(path, args, env: env, into: IO.binstream(:stdio, :line))
    status
  end

  defp rerun_result_line(task, args, env) do
    {output, status} = System.cmd("mix", [task | args], env: env)
    {before, last} = output |> String.trim_trailing() |> String.split("\n") |> Enum.split(-1)

    if before != [], do: IO.puts(:stderr, Enum.join(before, "\n"))
    if last != [""], do: IO.puts(last)
    status
  end

  @doc """
  Runs the `{:run, command}` fix of each failed step in `results` from `cd:`
  (the project root by default) and prints the fixes that need a person.
  `dry_run: true` prints the commands instead. Returns `{:error, commands}`
  naming each that exited non-zero, every other having still run.
  """
  @spec apply_fixes([Result.t()], keyword()) :: :ok | {:error, [String.t()]}
  def apply_fixes(results, opts \\ []) do
    cd = Keyword.get_lazy(opts, :cd, &Gatehouse.Config.root/0)
    {commands, manual} = fix_plan(results)

    failed =
      for command <- commands, not fixed?(command, cd, opts[:dry_run]), do: command

    for {name, fix} <- manual, do: Mix.shell().info("needs you: #{name}: #{fix_text(fix)}")
    if commands == [] and manual == [], do: Mix.shell().info("fix: nothing to fix")
    if failed == [], do: :ok, else: {:error, failed}
  end

  defp fixed?(command, _cd, true) do
    Mix.shell().info("would run: #{command}")
    true
  end

  defp fixed?(command, cd, _dry_run) do
    Mix.shell().info([:cyan, "==> #{command}", :reset])

    {output, status} =
      System.cmd("/bin/sh", ["-c", command],
        cd: cd,
        env: [{"MIX_ENV", to_string(Mix.env())}],
        stderr_to_stdout: true
      )

    Mix.shell().info(output)
    if status != 0, do: Mix.shell().error("#{command} exited #{status}")
    status == 0
  end
end
