defmodule Lagrange.Loop.Gate do
  @moduledoc """
  The run's check (`coding-loop/FR-003`): `mix gatehouse.run GATE --base
  BASE --json` in the worktree with `GATEHOUSE_ACTOR=agent`, read into the
  blocking findings the coder may see (file, line, message and the step's
  fix). A failing `test_integrity` or `readonly` step marks the check as
  gaming. A run that ended `environment` (the machine: a full disk, a read-only
  file system, Docker down; exit 75, `testing/FR-1059`; a build race that
  crashed the check before any step failed, `testing/FR-1230`) carries the kind and
  no finding of its own, for the runner to wait on and not send to a coder;
  so does a red that names no step, no summary line, no compile failure and
  shows no red step in its log (`harness`, `coding-loop/FR-525`,
  `coding-loop/FR-1672`). A run stopped at its wall time, by the lane
  gate's stop line or exit 124, carries `wall_time` with the last test result
  before the stop as its finding (`coding-loop/FR-803`).
  The run waits at most 60 minutes for a heavy-run seat
  (`GATEHOUSE_HEAVY_WAIT_MS`, `coding-loop/FR-012`) and ends `heavy_run` when
  the wait runs out.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{
    GateClass,
    GateWait,
    HostProfile,
    LoadAdmission,
    PrivateBuild,
    Ready,
    Verdict,
    VmSchedulers,
    Worktree
  }

  alias Lagrange.Loop.Gate.{Bundle, Route}

  @blocking ~w(failed blocked)
  @gaming ~w(test_integrity readonly)
  @tail 20
  @ansi ~r/\e\[[0-9;]*m/
  @summary ~r/^(?:\*\* \(Mix\) )?[\w.-]+: \d+ failed, \d+ skipped: (.+)$/
  @skipped ~r/^\s+([\w.-]+)\s+(?:skipped, |not run: )/m
  @compile_failed ~r/== Compilation error|\(CompileError\)/
  @no_deps ~r/Can't continue due to errors on dependencies\s*\z/
  @seat_start ~r/^lane-gate: seat \d+ of \S+ runs tree /
  @template_red ~r{the test template does not build[^\n]*}
  @red_line ~r/^lane-gate: red step (.+?): (.*)$/
  @red_named ~r/^red: (.+) failed after /
  @refused ~r/^\*\* \(Mix\) \S+ refused before its first step: (.+)$/
  @lane_failed ~r/^\s+(\S+) FAILED \((\d+)\), full log at /
  @violations ~r/^(?:(\S+): )?violations: (\d+)$/
  @stopped ~r/^lane-gate: .* ran over its wall time of (\d+) s; stopped\s*$/
  @timed_out 124
  @result ~r/^\s*(?:Failed: .+|.*\b[1-9]\d* failures?\b.*)$/
  @failure ~r/^\s*\d+\) \S.* \(\S+\)\s*$/
  @location ~r/^\s*(\S+\.exs):(\d+)\s*$/
  @alone ~r/([^\s,()]+\.exs):(\d+)/
  @unclean "the lanes left the machine or checkout unclean:"
  @left ~r/^\s+(\S+): (?:a test wrote it into the checkout;.*|links back into the checkout)\s*$/
  @finished ~r/^\s*Finished in ([\d.]+) seconds/
  @heavy_wait :timer.minutes(60)
  # Two hours of work after the two hours `lagrange-mix` waits for a seat at most.
  @deadline :timer.hours(4)
  # The gates `mix gatehouse.run` runs as a heavy run (`testing/FR-935`).
  @heavy ~w(prepush)
  @yield_every :timer.minutes(1)
  @yield_limit :timer.minutes(30)
  @kind "mix precommit"
  @route_wait 900
  @route_every :timer.minutes(1)

  @type finding :: %{
          step: String.t(),
          file: String.t() | nil,
          line: integer() | nil,
          message: String.t(),
          fix: String.t() | nil,
          owner: :agent | :person
        }
  @type check :: %{
          optional(:fix) => String.t(),
          optional(:tail) => String.t(),
          optional(:seat) => String.t(),
          optional(:red_step) => %{step: String.t(), message: String.t()},
          optional(:stop) => %{
            wall: integer() | nil,
            tests: String.t() | nil,
            route: String.t() | nil
          },
          route: %{String.t() => String.t() | nil},
          log: Path.t() | nil,
          exit: non_neg_integer(),
          duration_ms: non_neg_integer(),
          passed: boolean(),
          gaming: boolean(),
          findings: [finding()],
          failing: [String.t()],
          environment:
            :disk
            | :read_only
            | :docker
            | :heavy_run
            | :build_race
            | :load_red
            | :unreachable
            | :harness
            | :seat_output
            | :slot
            | :wall_time
            | :not_ready
            | :unknown
            | nil,
          tree: String.t()
        }

  @ssh_failed 255
  @tempfail 75
  @here %{"place" => "local", "seat" => nil, "reason" => nil}
  @seat_said ~r/^\s*(?:(?:lagrange-)?lane-gate|gatehouse\.remote):/m
  @no_seat ~r/^\s*gatehouse\.remote: no remote seat (\S+)\s*$/m
  @refusal ~r/^\s*gatehouse\.remote: \S+ refused the run\b/m
  @compiled_here ~r/== Compilation error|\(CompileError\)/

  @doc """
  Runs `gate` in `dir` against `base`. Option `:command` replaces the
  `mix gatehouse.run` argv head (a test passes a script); `:env` adds the
  loop's `GATEHOUSE_*` context variables. With `:host` the command runs in
  `dir` on that ssh destination (`:ssh` replaces the `ssh` executable), its
  output and exit status read as a local run's; a host ssh cannot reach
  ends the check `environment: :unreachable` with the command to fix it,
  and nothing runs here instead. `:log_dir` and `:run` place the output
  file (`coding-loop/FR-263`), local or remote. A local run with `:scope`
  (`{systemd_run, unit}`) runs as the user scope unit `unit` in the run
  slice (`deployment/FR-349`), out of the caller's own unit; `{systemd_run, unit,
  slice}` runs it in `slice`; either scope stops with the caller's own user
  unit (`coding-loop/FR-10320`). A local run of a
  gate `loop: [read_only:]` names (`:read_only` replaces the list) that finds
  the build lock held runs on a private build (`coding-loop/FR-450`,
  `Lagrange.Loop.PrivateBuild`). A local run first checks the worktree is
  ready (`coding-loop/FR-691`, `Lagrange.Loop.Ready`) and, refused, ends
  `environment` (`:disk` or `:not_ready`, exit 75) with the cause as its
  `fix:` and takes no seat; `ready: false` skips the check, a keyword list
  passes its options, and with `:command` given only `ready:` checks.

  A `precommit` with no `:host` runs on a remote seat with room, and here
  only on an overflow (`coding-loop/FR-1891`, `Lagrange.Loop.Gate.Route`): a remote seat's run
  goes through `mix gatehouse.remote precommit --seat NAME` (`:remote_command`
  replaces its argv head), read as a local run is, with `seat:` naming it; a
  green one on the check's tree records the tree's verdict; one the seat
  refused, or lost twice, runs here. A refusal while this host's load per
  core is over the seat's waits instead (`coding-loop/FR-1503`): the seat's
  report is read every minute (`:route_sleep` replaces `Process.sleep/1`)
  and the run sent again once the seat is under its ceiling, up to
  `:route_wait` seconds (900; 0 for no wait). The log begins with the route line. With
  `:command` given, only `route: true` routes. A `prepush` is routed the same
  way, as the kind `prepush`, only with `route: true` (`coding-loop/FR-729`,
  the loop's staging and landing prepush): a remote win runs `mix
  gatehouse.remote prepush --seat NAME` and takes no local heavy seat.

  While the loop host's one-minute load per core left by steal is over
  `:route_floor` (`coding-loop/FR-764`; nil or 0 keeps the route above;
  `:load_reader` replaces `HostProfile.reading/0`), a remote seat's run
  boots no Mix here: `Lagrange.Loop.Gate.Bundle` sends the worktree's tree,
  the ready check waits for a run that falls back here, and the route line
  says `compile on SEAT`. A remote command whose executable resolves to
  `lagrange-mix` (the shim of `coding-loop/FR-1919`, which would send the
  client to a seat with no seat of its own) takes that bundle route at any
  load (`coding-loop/FR-764/S4`), and a remote run whose output says
  `gatehouse.remote: no remote seat NAME` runs here as the harness's fault,
  `harness: ...`, never as the seat's verdict (`coding-loop/FR-764/S5`).
  A `mix gatehouse.remote` call that exits non-zero
  with no seat line and no `lane-gate:` or `gatehouse.remote:` line is this
  host's refusal (`coding-loop/FR-824`): the worktree is made ready once
  (the ready check, then `mix deps.compile`, `:deps_command` replacing its
  argv) and the seat called once more; a second one runs here as `not ready
  here: LINE`. Only a call that printed `gatehouse.remote: SEAT refused the
  run` is the seat's refusal; any other failure with no seat line, a
  compile error here among them, was not sent and runs here at once as
  `SEAT not sent: mix gatehouse.remote failed here (exit N)`
  (`coding-loop/FR-1503`). Every check carries `route: %{"place", "seat", "reason"}`.
  `:yield` (a function `yielding/3` passes) runs before a run here, never
  before a run on a remote seat. `:seat_wait` (a function of an event kind and
  its data) is told when the gate begins to wait for a seat and when one takes
  it (`coding-loop/FR-12302`).
  """
  @spec check(Path.t(), String.t(), String.t(), keyword()) :: check()
  def check(dir, gate, base, opts \\ []) do
    [exe | head] = Keyword.get(opts, :command, ["mix", "gatehouse.run"])
    tree = Worktree.snapshot_tree(dir)

    started = System.monotonic_time(:millisecond)

    env = [
      {"GATEHOUSE_ACTOR", "agent"},
      {"GATEHOUSE_LOOP", "1"},
      {"MIX_ENV", "test"},
      {"CLAUDECODE", nil},
      {"GATEHOUSE_HEAVY_WAIT_MS", Integer.to_string(@heavy_wait)}
      | VmSchedulers.env(
          [heavy: gate in @heavy] ++ Keyword.take(opts, [:seats, :cpus, :loop_env])
        ) ++
          prepush_grant(gate, opts) ++ Keyword.get(opts, :env, [])
    ]

    argv = scoped([exe | head ++ [gate, "--base", base, "--json"]], opts[:host], opts[:scope])

    local = fn ->
      if opts[:host],
        do: local(argv, dir, env, opts),
        else:
          PrivateBuild.run(dir, gate, read_only(dir, opts), &local(argv, dir, env ++ &1, opts))
    end

    over = route?(gate, opts) && (over(opts) || shim(opts))

    {check, out, status} =
      if over do
        routed(dir, gate, tree, env, fn -> readied(dir, gate, opts, local) end, over, opts)
      else
        readied(dir, gate, opts, fn ->
          if route?(gate, opts),
            do: routed(dir, gate, tree, env, local, nil, opts),
            else: here(local, opts)
        end)
      end

    log = write_log(out, gate, tree, opts)

    check
    |> routed_stop(out)
    |> Map.put_new(:route, @here)
    |> Map.update!(:findings, fn found -> Enum.map(found, &Map.put(&1, :log, log)) end)
    |> Map.merge(%{
      tree: tree,
      exit: status,
      duration_ms: System.monotonic_time(:millisecond) - started,
      log: log
    })
  end

  @doc """
  Wraps `check` so every call runs on the profile's `verify_host`; else,
  with the profile's `route_floor` (default its `load_per_core`), every
  call routes under that floor (`coding-loop/FR-764`), and its `route_wait`
  bounds a refused gate's wait (`coding-loop/FR-1503`); a profile with
  none of them gives `check` back.
  """
  @spec on_host((Path.t(), String.t(), String.t(), keyword() -> check()), map() | nil) ::
          (Path.t(), String.t(), String.t(), keyword() -> check())
  def on_host(check, %{verify_host: host}) when is_binary(host),
    do: fn dir, gate, base, opts ->
      check.(dir, gate, base, Keyword.put_new(opts, :host, host))
    end

  def on_host(check, %HostProfile{} = profile) do
    given =
      for {key, value} <- [
            route_floor: profile.route_floor || profile.load_per_core,
            route_wait: profile.route_wait
          ],
          value != nil,
          do: {key, value}

    case given do
      [] -> check
      given -> fn dir, gate, base, opts -> check.(dir, gate, base, Keyword.merge(given, opts)) end
    end
  end

  def on_host(check, _profile), do: check

  defp read_only(dir, opts),
    do: Keyword.get_lazy(opts, :read_only, fn -> Lagrange.Loop.Config.load(dir)[:read_only] end)

  defp ready(dir, gate, opts) do
    case opts[:host] == nil and Keyword.get(opts, :ready, not Keyword.has_key?(opts, :command)) do
      false -> :ok
      true -> Ready.check(dir, kind: ready_kind(gate))
      given -> Ready.check(dir, Keyword.put_new(given, :kind, ready_kind(gate)))
    end
  end

  defp readied(dir, gate, opts, run) do
    case ready(dir, gate, opts) do
      {:refused, kind, line} -> {refused(kind, line), line, @tempfail}
      :ok -> run.()
    end
  end

  # coding-loop/FR-764: the load per core and the floor while the loop host
  # is over it, else nil.
  defp over(opts) do
    with floor when is_number(floor) and floor > 0 <- opts[:route_floor],
         %{load: load, cores: cores} = reading when cores > 0 <-
           (opts[:load_reader] || (&HostProfile.reading/0)).(),
         per_core = load / LoadAdmission.cores(reading),
         true <- per_core > floor do
      {per_core, floor}
    else
      _ -> nil
    end
  end

  # coding-loop/FR-764/S4: :shim when the remote command is the lagrange-mix
  # shim, which would send `mix gatehouse.remote` itself to a seat where
  # GATEHOUSE_LOCAL_ONLY=1 leaves it no seat; else nil.
  defp shim(opts) do
    [exe | _] = Keyword.get(opts, :remote_command, ["mix", "gatehouse.remote"])
    if Worktree.seat_built?(exe), do: :shim
  end

  # coding-loop/FR-2018: the runner's own prepush holds the grant, the
  # train's unless its caller names the verdict.
  defp prepush_grant(gate, opts) when gate in @heavy,
    do: [{"GATEHOUSE_PREPUSH_BY", opts[:prepush_by] || "loop-train"}]

  defp prepush_grant(_gate, _opts), do: []

  defp ready_kind("prepush"), do: :prepush
  defp ready_kind(_gate), do: :precommit

  defp refused(kind, line),
    do: %{passed: false, gaming: false, findings: [], failing: [], environment: kind, fix: line}

  @doc """
  Wraps `check` so a light gate run here first waits while a heavy run is on
  the machine (a running proof or an aged heavy run) and the load is over the
  bound `per_core` gives, halved as `Lagrange.Loop.LoadAdmission.measure/2`
  halves it (`coding-loop/FR-673`). It reads the load every minute and starts
  the gate once the load falls or after `:limit_ms` (30 minutes) of waiting.
  The wait runs as `check/4`'s `:yield`, so a precommit routed to a remote
  seat does not wait. A heavy gate, a check on another host (`:host`) and a
  `nil` `per_core` never wait. `:reader` replaces `HostProfile.reading/0`, `:sleep`
  `Process.sleep/1`.
  """
  @spec yielding(
          (Path.t(), String.t(), String.t(), keyword() -> check()),
          number() | nil,
          keyword()
        ) ::
          (Path.t(), String.t(), String.t(), keyword() -> check())
  def yielding(check, per_core, opts \\ [])

  def yielding(check, nil, _opts), do: check

  def yielding(check, per_core, opts) do
    reader = opts[:reader] || (&HostProfile.reading/0)
    sleep = opts[:sleep] || (&Process.sleep/1)
    limit = Keyword.get(opts, :limit_ms, @yield_limit)

    fn dir, gate, base, check_opts ->
      check_opts =
        if gate in @heavy or check_opts[:host] != nil,
          do: check_opts,
          else:
            Keyword.put(check_opts, :yield, fn ->
              yield(gate, per_core, reader, sleep, limit, 0)
            end)

      check.(dir, gate, base, check_opts)
    end
  end

  defp yield(_gate, _per_core, _reader, _sleep, limit, waited) when waited >= limit, do: :ok

  defp yield(gate, per_core, reader, sleep, limit, waited) do
    reading = reader.()
    %{load: load, bound: bound, over: over} = LoadAdmission.measure(per_core, reading)

    if over and (reading.proof or Map.get(reading, :aged) != nil) do
      if waited == 0,
        do: IO.puts("#{gate} waits for a heavy run: load #{figure(load)} over #{figure(bound)}")

      sleep.(@yield_every)
      yield(gate, per_core, reader, sleep, limit, waited + @yield_every)
    end
  end

  defp figure(x), do: :erlang.float_to_binary(x / 1, decimals: 1)

  defp here(local, opts) do
    if yield = opts[:yield], do: yield.()
    local.()
  end

  defp local(argv, dir, env, opts) do
    case run(argv, dir, env, opts[:host], opts) do
      {:unreachable, out} -> {unreachable(opts[:host], out), out, @ssh_failed}
      {out, status} -> {parse(out, status), out, status}
    end
  end

  # coding-loop/FR-723: a precommit with no verify_host is routed; a test
  # that replaces the command routes only with `route: true`. coding-loop/FR-729:
  # a prepush is routed only when its caller (staging, the landing) passes
  # `route: true`.
  defp route?("precommit", opts),
    do: opts[:host] == nil and Keyword.get(opts, :route, not Keyword.has_key?(opts, :command))

  defp route?("prepush", opts), do: opts[:host] == nil and opts[:route] == true
  defp route?(_gate, _opts), do: false

  defp routed(dir, gate, tree, env, local, over, opts) do
    kind = kind(gate)

    case choose(dir, kind) do
      {:local, nil} ->
        here(local, opts)

      {:local, line} ->
        {check, out, status} = recorded(local, kind, opts)
        reason = String.replace_prefix(line, "route #{kind}: ", "")
        {Map.put(check, :route, %{@here | "reason" => reason}), line <> "\n" <> out, status}

      {{:remote, seat}, line} ->
        sender =
          if over,
            do: fn seat -> fn -> bundled(seat, dir, gate) end end,
            else: fn seat -> fn -> on_seat(seat, dir, gate, env, opts) end end

        line = if over, do: line <> "; " <> compile_line(seat, over), else: line
        send = sender.(seat)
        placed(opts, :remote)
        {sent, waited} = waited(again_if_lost(send.(), send), seat, dir, send, opts)
        {seat, sent, spilled} = spill(sent, seat, dir, sender)
        if not match?({:ran, _, _, _}, sent), do: placed(opts, :gate)
        line = Enum.join([line | waited ++ spilled], "\n")

        case sent do
          {:ran, out, status, host_tree} ->
            if status == 0 and host_tree == tree,
              do:
                Gatehouse.Verdicts.record(dir, %{
                  tree: tree,
                  gate: gate,
                  status: "ok",
                  seat: seat.name
                })

            route = %{"place" => "remote", "seat" => seat.name, "reason" => nil}

            {parse(out, status) |> Map.put(:seat, seat.name) |> Map.put(:route, route),
             line <> "\n" <> out, status}

          {:refused, said, reason} ->
            {check, out, status} = recorded(local, kind, opts)
            here = "route: #{seat.name} #{reason}; running here"
            route = %{@here | "seat" => seat.name, "reason" => said_reason(seat, reason, said)}

            {Map.put(check, :route, route),
             Enum.join([line, String.trim_trailing(said), here, out], "\n"), status}

          {:not_sent, said, status} ->
            {check, out, local_status} = recorded(local, kind, opts)
            reason = "#{seat.name} not sent: mix gatehouse.remote failed here (exit #{status})"
            route = %{@here | "seat" => seat.name, "reason" => reason}

            {Map.put(check, :route, route),
             Enum.join(
               [line, String.trim_trailing(said), "route: #{reason}; running here", out],
               "\n"
             ), local_status}

          {:not_ready, said, reason} ->
            {check, out, status} = recorded(local, kind, opts)
            here = "route: #{reason}; running here"

            {Map.put(check, :route, %{@here | "reason" => reason}),
             Enum.join([line, String.trim_trailing(said), here, out], "\n"), status}
        end
    end
  end

  # testing/FR-9184: a seat's refusal sends the run to a fallback seat once before it stays here.
  defp spill({:refused, _said, _reason} = sent, seat, dir, sender) do
    case Route.fallback(dir, seat) do
      nil ->
        {seat, sent, []}

      other ->
        {other, sender.(other).(),
         ["route: #{seat.name} refused; the run spills to #{other.name}"]}
    end
  end

  defp spill(sent, seat, _dir, _sender), do: {seat, sent, []}

  # coding-loop/FR-10185: where the gate runs now, `:remote` or `:gate`, for the turn limit.
  defp placed(opts, place) do
    if placed = opts[:placed], do: placed.(place)
    :ok
  end

  # coding-loop/FR-1891: a lost seat is asked once more before the run overflows here.
  defp again_if_lost({:refused, _said, "lost " <> _}, send), do: send.()
  defp again_if_lost(sent, _send), do: sent

  # coding-loop/FR-1503: a seat's refusal while this host is the busier per
  # core waits for the seat, asking its report every minute, up to
  # `:route_wait` seconds. Where this host's mix is lagrange-mix the run here
  # builds nothing here and asks every check host itself, so nothing waits.
  defp waited({:refused, _said, "refused the run" <> _} = sent, seat, dir, send, opts) do
    bound = Keyword.get(opts, :route_wait, @route_wait)

    with nil <- shim(opts),
         true <- is_number(bound) and bound > 0,
         {here, there} <- Route.busier_here(dir, seat) do
      note =
        "route: #{seat.name} refused; load per core #{number(here)} here over " <>
          "#{number(there)} on #{seat.name}; waiting up to #{bound} s"

      sleep = Keyword.get(opts, :route_sleep, &Process.sleep/1)
      wait_seat(sent, seat, send, {bound, sleep}, 0, [note])
    else
      _ -> {sent, []}
    end
  end

  defp waited(sent, _seat, _dir, _send, _opts), do: {sent, []}

  defp wait_seat(sent, seat, _send, {bound, _sleep}, waited, notes) when waited >= bound,
    do: {sent, notes ++ ["route: the wait for #{seat.name} ended at the bound of #{bound} s"]}

  defp wait_seat(sent, seat, send, {_bound, sleep} = wait, waited, notes) do
    sleep.(@route_every)
    waited = waited + div(@route_every, 1000)

    if Route.under_ceiling?(seat) do
      case send.() do
        {:refused, _said, "refused the run" <> _} = again ->
          wait_seat(again, seat, send, wait, waited, notes)

        again ->
          {again, notes ++ ["route: #{seat.name} asked again after #{waited} s"]}
      end
    else
      wait_seat(sent, seat, send, wait, waited, notes)
    end
  end

  defp number(x), do: Gatehouse.HeavyRun.Seat.number(x)

  defp compile_line(seat, :shim), do: "compile on #{seat.name} (this host's mix is lagrange-mix)"

  defp compile_line(seat, {per_core, floor}),
    do:
      "compile on #{seat.name} (local load #{Gatehouse.HeavyRun.Seat.number(per_core)} " <>
        "per core over the floor #{Gatehouse.HeavyRun.Seat.number(floor)})"

  defp said_reason(seat, reason, said) do
    case last_line(said) do
      "" -> "#{seat.name} #{reason}"
      last -> "#{seat.name} #{reason}: #{last}"
    end
  end

  defp last_line(out) do
    lines = out |> String.replace(@ansi, "") |> String.split("\n") |> Enum.map(&String.trim/1)
    lines |> Enum.reject(&(&1 == "")) |> List.last() || ""
  end

  # The route kind of a gate, as the heavy queue names its runs.
  defp kind("precommit"), do: @kind
  defp kind(gate), do: gate

  defp choose(dir, kind) do
    Route.choose(dir, kind)
  rescue
    error -> {:local, "route #{kind}: #{Exception.message(error)} -> local"}
  end

  # A local precommit's seconds in the seat history, for the next decision;
  # a remote run's never, which would skew the local duration.
  # A local prepush's seconds include its wait for a heavy seat, so its
  # duration stays the one its gate runs record.
  defp recorded(local, @kind, opts) do
    if yield = opts[:yield], do: yield.()
    started = System.monotonic_time(:millisecond)
    {_check, _out, status} = result = local.()
    seconds = (System.monotonic_time(:millisecond) - started) / 1000
    queue = Gatehouse.HeavyRun.Queue.dir()

    Gatehouse.HeavyRun.Queue.Tickets.locked(queue, fn ->
      Gatehouse.HeavyRun.Seat.record(@kind, seconds, status, nil)
    end)

    result
  end

  defp recorded(local, _kind, opts), do: here(local, opts)

  # coding-loop/FR-824: a call this host refused is retried once, after the
  # worktree is made ready.
  defp on_seat(seat, dir, gate, env, opts) do
    call = fn -> remote_call(seat, dir, gate, env, opts) end

    with {:local, first} <- call.(),
         {:prepared, :ok, _first} <- {:prepared, prepared(dir, gate, env, opts), first},
         {:local, again} <- call.() do
      {:not_ready, first <> "\n" <> again, "not ready here: " <> last_line(again)}
    else
      {:prepared, {:refused, line}, first} ->
        {:not_ready, first <> "\n" <> line, "not ready here: " <> last_line(line)}

      sent ->
        sent
    end
  end

  defp remote_call(seat, dir, gate, env, opts) do
    [exe | head] = Keyword.get(opts, :remote_command, ["mix", "gatehouse.remote"])

    {out, status} =
      Lagrange.Loop.Spawn.cmd(exe, head ++ [gate, "--seat", seat.name],
        deadline: @deadline,
        cd: dir,
        env: env,
        into: GateWait.into(opts[:seat_wait]),
        stderr_to_stdout: true
      )

    cond do
      status == 0 or host_tree(out) != nil or
          Regex.match?(@no_seat, String.replace(out, @ansi, "")) ->
        classified(out, status)

      refusal?(out) ->
        {:refused, out, "refused the run (exit #{status})"}

      Regex.match?(@compiled_here, out) ->
        {:not_sent, out, status}

      seat_said?(out) ->
        {:not_sent, out, status}

      true ->
        {:local, out}
    end
  end

  defp bundled(seat, dir, gate) do
    case Bundle.send(seat, dir, gate) do
      {:error, reason} -> {:refused, "", reason}
      {out, status} -> classified(out, status)
    end
  end

  # coding-loop/FR-1503: the line `mix gatehouse.remote` prints when the seat
  # refused the run.
  defp refusal?(out), do: Regex.match?(@refusal, String.replace(out, @ansi, ""))

  # coding-loop/FR-764/S5: a nested remote client that found no seat is the
  # harness's fault, never the seat's verdict, even after a seat line.
  defp classified(out, status) do
    case {Regex.run(@no_seat, String.replace(out, @ansi, "")), host_tree(out), status} do
      {[_, name], _, _} ->
        {:not_ready, out, "harness: gatehouse.remote found no remote seat #{name}"}

      {nil, tree, status} ->
        seat_run(out, tree, status)
    end
  end

  defp seat_run(out, host_tree, status) do
    case {host_tree, status} do
      {nil, _} -> {:refused, out, "refused the run (exit #{status})"}
      {_, @ssh_failed} -> {:refused, out, "lost the connection after the run started (exit 255)"}
      {host_tree, status} -> {:ran, out, status, host_tree}
    end
  end

  defp seat_said?(out), do: Regex.match?(@seat_said, String.replace(out, @ansi, ""))

  defp prepared(dir, gate, env, opts) do
    case ready(dir, gate, opts) do
      {:refused, _kind, line} ->
        {:refused, line}

      :ok ->
        [exe | head] = Keyword.get(opts, :deps_command, ["mix", "deps.compile"])

        case Lagrange.Loop.Spawn.cmd(exe, head,
               cd: dir,
               env: env,
               into: GateWait.into(opts[:seat_wait]),
               stderr_to_stdout: true,
               deadline: @deadline
             ) do
          {_out, 0} -> :ok
          {out, _status} -> {:refused, out}
        end
    end
  end

  # The host's seat line, `lane-gate: seat N of REPO runs tree TREE`: the
  # run started there.
  defp host_tree(out) do
    out
    |> String.split("\n")
    |> Enum.find_value(fn line ->
      if String.starts_with?(line, "lane-gate: seat ") do
        case Regex.run(~r/ runs tree ([0-9a-f]+)/, line) do
          [_, tree] -> tree
          _ -> ""
        end
      end
    end)
  end

  @doc false
  def scoped(argv, nil, {systemd_run, unit}) when is_binary(systemd_run),
    do: scoped(argv, nil, {systemd_run, unit, Lagrange.Loop.Limits.slice()})

  def scoped(argv, nil, {systemd_run, unit, slice}) when is_binary(systemd_run) do
    bind =
      for owner <- List.wrap(own_unit()), p <- ~w(BindsTo After), do: "--property=#{p}=#{owner}"

    [systemd_run, "--user", "--scope", "--quiet", "--collect"] ++
      bind ++ ["--slice=" <> slice, "--unit=" <> unit, "--" | argv]
  end

  def scoped(argv, _host, _scope), do: argv

  @doc """
  The unit of this process's own user manager it runs in, a `.service` or
  `.scope`, read from `/proc/self/cgroup`; nil outside one.
  """
  @spec own_unit() :: String.t() | nil
  def own_unit do
    with {:ok, status} <- File.read("/proc/self/status"),
         [_, uid] <- Regex.run(~r/^Uid:\s+(\d+)/m, status),
         {:ok, cgroup} <- File.read("/proc/self/cgroup"),
         [_, path] <- Regex.run(~r{/user@#{uid}\.service/(\S+)}, cgroup) do
      path
      |> String.split("/")
      |> Enum.filter(&(&1 =~ ~r/\.(service|scope)$/ and &1 != "init.scope"))
      |> List.last()
    else
      _ -> nil
    end
  end

  @doc "The remote shell line that runs `argv` in `dir` under `env`."
  @spec remote(Path.t(), [{String.t(), String.t() | nil}], [String.t()]) :: String.t()
  def remote(dir, env, argv) do
    env = env |> Enum.reverse() |> Enum.uniq_by(&elem(&1, 0)) |> Enum.reverse()
    unset = for {name, nil} <- env, do: ["-u", name]
    set = for {name, value} when is_binary(value) <- env, do: name <> "=" <> value

    "cd #{word(dir)} && " <>
      Enum.map_join(["env" | List.flatten(unset)] ++ set ++ argv, " ", &word/1)
  end

  defp run([exe | args], dir, env, nil, opts),
    do:
      Lagrange.Loop.Spawn.cmd(exe, args,
        cd: dir,
        env: env,
        into: GateWait.into(opts[:seat_wait]),
        stderr_to_stdout: true,
        deadline: @deadline
      )

  defp run(argv, dir, env, host, opts) do
    ssh = Keyword.get(opts, :ssh, "ssh")
    args = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, remote(dir, env, argv)]

    into = GateWait.into(opts[:seat_wait])

    case Lagrange.Loop.Spawn.cmd(ssh, args,
           into: into,
           stderr_to_stdout: true,
           deadline: @deadline
         ) do
      {out, @ssh_failed} -> {:unreachable, out}
      result -> result
    end
  end

  defp unreachable(host, out) do
    said = out |> String.trim() |> String.split("\n") |> List.last()

    %{
      passed: false,
      gaming: false,
      findings: [],
      failing: [],
      environment: :unreachable,
      fix:
        "the verify host #{host} did not answer (#{said}); make `ssh -o BatchMode=yes #{host} true` " <>
          "succeed, or remove verify_host from the host profile to verify here"
    }
  end

  defp word(word) do
    if Regex.match?(~r/\A[A-Za-z0-9_.\/@:=+,-]+\z/, word),
      do: word,
      else: "'" <> String.replace(word, "'", "'\\''") <> "'"
  end

  defp write_log(out, gate, tree, opts) do
    dir = Keyword.get(opts, :log_dir) || Path.join(System.tmp_dir!(), "lagrange-gates")
    run = opts |> Keyword.get(:run, "") |> to_string() |> String.slice(0, 8)
    stem = Enum.join(Enum.reject([run, gate, String.slice(tree, 0, 7)], &(&1 == "")), "-")

    with :ok <- File.mkdir_p(dir),
         path = fresh(dir, stem),
         :ok <- File.write(path, out) do
      path
    else
      _ -> nil
    end
  end

  defp fresh(dir, stem) do
    Enum.find_value(0..9999, fn n ->
      path = Path.join(dir, stem <> if(n == 0, do: "", else: "-#{n}") <> ".log")
      if !File.exists?(path), do: path
    end)
  end

  @doc """
  The check `--json` output and exit status describe. The last JSON line of
  a step is its verdict, and each finding carries the step's `owner`
  (`gates/FR-035`). A red whose test template does not build is one `migrations`
  finding naming its migration, never a harness fault (`coding-loop/FR-10242`). A red
  whose JSON lines name no failing step takes its
  findings from the gate's summary line, else from the suite's own red and the
  paths its tests left in the checkout (`coding-loop/FR-811`,
  `coding-loop/FR-812`), else from a compile failure, else
  ends `environment: :harness` with the output's tail (`coding-loop/FR-525`):
  `:slot` when it ends with errors on dependencies and `:seat_output` when a
  check seat ran it (`coding-loop/FR-796`). A stop at the wall time is read
  before all of these (`coding-loop/FR-803`): its step lines are partial.
  """
  @spec parse(String.t(), non_neg_integer()) :: map()
  def parse(out, status) do
    lines = out |> String.replace(@ansi, "") |> String.split("\n")
    stop = Enum.find_index(lines, &Regex.match?(@stopped, &1))

    if stop != nil or status == @timed_out,
      do: stopped(lines, stop),
      else: judged(out, status)
  end

  # The stop's check: the last test result before it as the one finding, and
  # nothing a dying VM printed after that result.
  defp stopped(lines, stop) do
    before = if stop, do: Enum.take(lines, stop), else: lines
    at = before |> Enum.with_index() |> Enum.reverse() |> Enum.find(&result?/1)

    {message, kept} =
      case at do
        {line, i} -> {String.trim(line), Enum.take(before, i + 1)}
        nil -> {"no test result before the stop", before}
      end

    %{
      passed: false,
      gaming: false,
      findings: [agent_finding("tests", message)],
      failing: ["tests"],
      environment: :wall_time,
      tail: kept |> Enum.join("\n") |> tail(),
      stop: %{
        wall: stop && lines |> Enum.at(stop) |> capture(@stopped) |> String.to_integer(),
        tests: kept |> Enum.reverse() |> Enum.find_value(&capture(&1, @finished)),
        route: predicted(hd(lines))
      }
    }
  end

  defp result?({line, _i}), do: Regex.match?(@result, line)

  defp capture(line, regex) do
    with [_, found] <- Regex.run(regex, line), do: found
  end

  # A routed check was parsed without the log's first line, the route's.
  defp routed_stop(%{stop: stop} = check, out),
    do: %{
      check
      | stop: %{stop | route: out |> String.split("\n", parts: 2) |> hd() |> predicted()}
    }

  defp routed_stop(check, _out), do: check

  # What the route line expected of the seat it chose: `SEAT N s`.
  defp predicted("route " <> _ = line) do
    with to when is_binary(to) <- capture(line, ~r/ -> (\S+)/),
         s when is_binary(s) <- capture(line, predicted_of(to)),
         do: s <> " s"
  end

  defp predicted(_line), do: nil

  defp predicted_of("local"), do: ~r/\blocal \S+ (\d+) s\b/
  defp predicted_of(seat), do: Regex.compile!("\\b#{Regex.escape(seat)} (\\d+) s\\b")

  defp judged(out, status) do
    steps = out |> String.split("\n") |> Enum.flat_map(&step_line/1) |> last_per_step()
    failing = for %{"status" => s} = step <- steps, s in @blocking, do: step
    environment = environment(steps, status, failing, out)

    findings =
      for step <- failing, finding <- step_findings(step) do
        %{
          step: step["name"],
          file: finding["file"],
          line: finding["line"],
          message: finding["message"] || "",
          fix: step["fix"],
          owner: if(step["owner"] == "person", do: :person, else: :agent)
        }
      end

    {findings, environment} =
      cond do
        status == 0 -> {findings, environment}
        Verdict.memory_end?(out) -> {[], :harness}
        red = Regex.run(@template_red, out) -> {[agent_finding("migrations", hd(red))], nil}
        Verdict.template_lost?(out) -> {[], :harness}
        environment != nil -> {findings, environment}
        harness = machine(out, status) -> {[], harness}
        findings == [] -> unnamed(out)
        true -> {findings, environment}
      end

    names = names(findings, failing, out)

    skipped =
      for [name] <- Regex.scan(@skipped, String.replace(out, @ansi, ""), capture: :all_but_first),
          do: name

    check = %{
      passed: status == 0 and names == [],
      gaming: Enum.any?(names, &(&1 in @gaming and &1 not in skipped)),
      findings: findings,
      failing: names,
      environment: environment
    }

    case environment do
      :seat_output -> check |> Map.put(:tail, tail(out)) |> put_red_step(out)
      kind when kind in [:harness, :slot] -> Map.put(check, :tail, tail(out))
      _ -> check
    end
  end

  # A suite red that names its failed lanes keeps their names beside its tests (`coding-loop/FR-811`).
  defp names([%{step: "test", file: file} | _], [], out) when is_binary(file) do
    case out |> plain() |> lanes_red() do
      nil -> ["test"]
      red -> [red.step]
    end
  end

  defp names(findings, _failing, _out), do: findings |> Enum.map(& &1.step) |> Enum.uniq()

  defp plain(out), do: out |> String.replace(@ansi, "") |> String.split("\n")

  defp put_red_step(check, out) do
    case out |> plain() |> red_step() do
      nil -> check
      red -> Map.put(check, :red_step, red)
    end
  end

  @doc """
  A seat output run again that still names no step (`coding-loop/FR-796`):
  the step its log shows red, as the one finding, else a harness fault
  (`coding-loop/FR-1672`).
  """
  @spec named(map()) :: map()
  def named(%{red_step: %{step: step, message: message}} = check),
    do: %{check | environment: nil, findings: [agent_finding(step, message)], failing: [step]}

  def named(check), do: %{check | environment: :harness}

  # `coding-loop/FR-1672`: the step a log shows red when no step line or
  # summary names it: the lane gate's red line, a gatehouse `red:` line, a
  # refusal before the first step, a failed test lane, or the rows above a
  # product step's `violations: N`, or failed ExUnit tests (`coding-loop/FR-10398`).
  defp red_step(lines) do
    Enum.find_value(
      [
        &lane_gate_red/1,
        &gatehouse_red/1,
        &refused_red/1,
        &lanes_red/1,
        &violations_red/1,
        &tests_red/1
      ],
      & &1.(lines)
    )
  end

  defp lane_gate_red(lines) do
    Enum.find_value(lines, fn line ->
      with [_, step, message] <- Regex.run(@red_line, String.trim(line)),
           do: %{step: step, message: message}
    end)
  end

  defp gatehouse_red(lines) do
    Enum.find_value(lines, fn line ->
      with [_, step] <- Regex.run(@red_named, String.trim(line)),
           do: %{step: step, message: printed(lines, step)}
    end)
  end

  defp refused_red(lines) do
    Enum.find_value(lines, fn line ->
      with [_, why] <- Regex.run(@refused, String.trim(line)) do
        said = Enum.find(lines, "", &String.starts_with?(&1, "prepush: "))
        %{step: "refused before its first step", message: String.trim("#{said}\n#{why}")}
      end
    end)
  end

  defp lanes_red(lines) do
    case for line <- lines, [_, lane, _code] <- [Regex.run(@lane_failed, line)], do: lane do
      [] ->
        nil

      lanes ->
        first = lines |> Enum.drop_while(&(not Regex.match?(~r/^\s+1\) /, &1))) |> Enum.take(3)
        %{step: "tests: " <> Enum.join(lanes, ", "), message: lines_text(first, lanes)}
    end
  end

  defp tests_red(lines) do
    text = Enum.join(lines, "\n")
    if GateClass.tests(text) != [], do: %{step: "tests", message: tail(text)}
  end

  defp lines_text([], lanes), do: Enum.join(lanes, ", ") <> " failed"
  defp lines_text(first, _lanes), do: first |> Enum.map(&String.trim/1) |> Enum.join("\n")

  defp violations_red(lines) do
    case lines |> Enum.with_index() |> Enum.filter(&Regex.match?(@violations, elem(&1, 0))) do
      [] ->
        nil

      found ->
        {line, i} = List.last(found)
        [_, name | _] = Regex.run(@violations, line)

        rows =
          lines |> Enum.take(i) |> Enum.reverse() |> Enum.take_while(&(String.trim(&1) != ""))

        group = same_source(rows)
        %{step: violations_step(name, group, line), message: rows_text(group, line)}
    end
  end

  # The rows right above the count that name the same source as the last one.
  defp same_source([]), do: []

  defp same_source([last | _] = rows) do
    source = source(last)
    rows |> Enum.take_while(&(source(&1) == source)) |> Enum.reverse()
  end

  defp source(row), do: row |> String.split(": ", parts: 2) |> hd()

  defp violations_step(name, _group, _line) when name not in [nil, ""], do: name

  defp violations_step(_name, [row, _ | _], line) do
    case source(row) do
      file when file != row -> if file =~ ~r/\s/, do: String.trim(line), else: file
      _ -> String.trim(line)
    end
  end

  defp violations_step(_name, _group, line), do: String.trim(line)

  defp rows_text([], line), do: String.trim(line)
  defp rows_text(group, _line), do: group |> Enum.take(6) |> Enum.join("\n")

  defp step_line(line) do
    case JSON.decode(String.trim(line)) do
      {:ok, %{"name" => _, "status" => _} = step} -> [step]
      _ -> []
    end
  end

  defp last_per_step(steps) do
    last = Map.new(steps, &{&1["name"], &1})
    steps |> Enum.uniq_by(& &1["name"]) |> Enum.map(&last[&1["name"]])
  end

  # `coding-loop/FR-10398`: the reds `Lagrange.Loop.Verdict` gives the machine end
  # `environment`, whatever step lines or summary the dying run printed.
  defp machine(out, status) do
    case Verdict.classify(%{exit: status, log: out}) do
      {:harness, "oom-137"} -> :harness
      {:harness, "cold-build"} -> :slot
      _ -> nil
    end
  end

  defp unnamed(out) do
    lines = plain(out)

    case lines |> Enum.flat_map(&summarized/1) |> List.last() do
      names when is_list(names) ->
        {Enum.map(names, &agent_finding(&1, printed(lines, &1))), nil}

      nil ->
        cond do
          Regex.match?(@no_deps, out) -> {[], :slot}
          (red = suite_red(lines) ++ unclean(lines)) != [] -> {red, nil}
          Regex.match?(@compile_failed, out) -> {[agent_finding("compile", tail(out))], nil}
          Enum.any?(lines, &Regex.match?(@seat_start, &1)) -> {[], :seat_output}
          red = red_step(lines) -> {[agent_finding(red.step, red.message)], nil}
          true -> {[], :harness}
        end
    end
  end

  # `coding-loop/FR-811`: the tests the suite names on its last `fails alone:` line, else each failure it printed.
  defp suite_red(lines) do
    printed = failures(lines)

    case for "fails alone: " <> tests <- lines,
             [_ | _] = found <- [Regex.scan(@alone, tests)],
             do: found do
      [_ | _] = named ->
        for [_, file, line] <- List.last(named) do
          at = {file, String.to_integer(line)}

          test_finding(
            at,
            Enum.find_value(printed, "fails alone", &(elem(&1, 0) == at && elem(&1, 1)))
          )
        end

      _ ->
        for {at, message} <- printed, do: test_finding(at, message)
    end
  end

  defp failures([head, place | _] = lines) do
    with true <- Regex.match?(@failure, head),
         [_, file, line] <- Regex.run(@location, place) do
      block = lines |> Enum.take(@tail) |> Enum.take_while(&(String.trim(&1) != ""))
      [{{file, String.to_integer(line)}, Enum.join(block, "\n")} | failures(tl(lines))]
    else
      _ -> failures(tl(lines))
    end
  end

  defp failures(_lines), do: []

  # `coding-loop/FR-812`: each path a test left in the checkout.
  defp unclean(lines) do
    lines
    |> Enum.drop_while(&(not String.ends_with?(String.trim(&1), @unclean)))
    |> Enum.drop(1)
    |> Enum.take_while(&(&1 =~ ~r/^\s+\S/))
    |> Enum.flat_map(fn line ->
      case Regex.run(@left, line) do
        [_, path] -> [test_finding({path, nil}, String.trim(line))]
        nil -> []
      end
    end)
  end

  defp test_finding({file, line}, message),
    do: %{agent_finding("test", message) | file: file, line: line}

  defp summarized(line) do
    case Regex.run(@summary, String.trim(line), capture: :all_but_first) do
      [names] -> [names |> String.split(",") |> Enum.map(&String.trim/1)]
      nil -> []
    end
  end

  # The block the gate printed under `NAME failed:`, up to the next blank line.
  defp printed(lines, name) do
    lines
    |> Enum.drop_while(&(String.trim(&1) != name <> " failed:"))
    |> Enum.drop(1)
    |> Enum.take_while(&(String.trim(&1) != ""))
    |> Enum.join("\n")
    |> case do
      "" -> name <> " failed"
      message -> message
    end
  end

  defp agent_finding(step, message),
    do: %{step: step, file: nil, line: nil, message: message, fix: nil, owner: :agent}

  defp tail(out),
    do:
      out |> String.trim_trailing() |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")

  @kinds %{
    "disk" => :disk,
    "read-only" => :read_only,
    "docker" => :docker,
    "heavy_run" => :heavy_run,
    "build race" => :build_race,
    "load-red" => :load_red
  }

  # testing/FR-1230: a check that a build race crashed before any step failed
  # is the machine's, as a step that ended `environment` is.
  defp environment(steps, status, failing, out) do
    named = Enum.find_value(steps, &(&1["status"] == "environment" && &1["kind"]))

    cond do
      named -> Map.get(@kinds, named, :unknown)
      status == @tempfail -> :unknown
      status != 0 and failing == [] and Gatehouse.Environment.build_race(out) -> :build_race
      true -> nil
    end
  end

  defp step_findings(%{"findings" => [_ | _] = findings}), do: findings
  defp step_findings(step), do: [%{"message" => "#{step["name"]} #{step["status"]}"}]
end
