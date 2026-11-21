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
  so does a red that names no step, no summary line and no compile failure
  (`harness`, `coding-loop/FR-525`).
  The run waits at most 60 minutes for a heavy-run seat
  (`GATEHOUSE_HEAVY_WAIT_MS`, `coding-loop/FR-012`) and ends `heavy_run` when
  the wait runs out.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{HostProfile, LoadAdmission, VmSchedulers, Worktree}

  @blocking ~w(failed blocked)
  @gaming ~w(test_integrity readonly)
  @tail 20
  @ansi ~r/\e\[[0-9;]*m/
  @summary ~r/^(?:\*\* \(Mix\) )?[\w.-]+: \d+ failed, \d+ skipped: (.+)$/
  @compile_failed ~r/== Compilation error|\(CompileError\)|could not compile dependency/
  @heavy_wait :timer.minutes(60)
  # The gates `mix gatehouse.run` runs as a heavy run (`testing/FR-935`).
  @heavy ~w(prepush)
  @yield_every :timer.minutes(1)
  @yield_limit :timer.minutes(30)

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
            | :unreachable
            | :harness
            | :unknown
            | nil,
          tree: String.t()
        }

  @ssh_failed 255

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
  slice (`deployment/FR-349`), out of the caller's own unit.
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
      | VmSchedulers.env(Keyword.take(opts, [:seats, :cpus, :loop_env])) ++
          Keyword.get(opts, :env, [])
    ]

    argv = scoped([exe | head ++ [gate, "--base", base, "--json"]], opts[:host], opts[:scope])

    {check, out, status} =
      case run(argv, dir, env, opts[:host], opts) do
        {:unreachable, out} -> {unreachable(opts[:host], out), out, @ssh_failed}
        {out, status} -> {parse(out, status), out, status}
      end

    log = write_log(out, gate, tree, opts)

    check
    |> Map.update!(:findings, fn found -> Enum.map(found, &Map.put(&1, :log, log)) end)
    |> Map.merge(%{
      tree: tree,
      exit: status,
      duration_ms: System.monotonic_time(:millisecond) - started,
      log: log
    })
  end

  @doc """
  Wraps `check` so every call runs on the profile's `verify_host`; a
  profile without one gives `check` back.
  """
  @spec on_host((Path.t(), String.t(), String.t(), keyword() -> check()), map() | nil) ::
          (Path.t(), String.t(), String.t(), keyword() -> check())
  def on_host(check, %{verify_host: host}) when is_binary(host),
    do: fn dir, gate, base, opts ->
      check.(dir, gate, base, Keyword.put_new(opts, :host, host))
    end

  def on_host(check, _profile), do: check

  @doc """
  Wraps `check` so a light gate run here first waits while a heavy run is on
  the machine (a running proof or an aged heavy run) and the load is over the
  bound `per_core` gives, halved as `Lagrange.Loop.LoadAdmission.measure/2`
  halves it (`coding-loop/FR-673`). It reads the load every minute and starts
  the gate once the load falls or after `:limit_ms` (30 minutes) of waiting.
  A heavy gate, a check on another host (`:host`) and a `nil` `per_core`
  never wait. `:reader` replaces `HostProfile.reading/0`, `:sleep`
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
      if gate not in @heavy and check_opts[:host] == nil,
        do: yield(gate, per_core, reader, sleep, limit, 0)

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

  defp scoped(argv, nil, {systemd_run, unit}) when is_binary(systemd_run) do
    [systemd_run, "--user", "--scope", "--quiet", "--collect"] ++
      ["--slice=" <> Lagrange.Loop.Limits.slice(), "--unit=" <> unit, "--" | argv]
  end

  defp scoped(argv, _host, _scope), do: argv

  @doc "The remote shell line that runs `argv` in `dir` under `env`."
  @spec remote(Path.t(), [{String.t(), String.t() | nil}], [String.t()]) :: String.t()
  def remote(dir, env, argv) do
    env = env |> Enum.reverse() |> Enum.uniq_by(&elem(&1, 0)) |> Enum.reverse()
    unset = for {name, nil} <- env, do: ["-u", name]
    set = for {name, value} when is_binary(value) <- env, do: name <> "=" <> value

    "cd #{word(dir)} && " <>
      Enum.map_join(["env" | List.flatten(unset)] ++ set ++ argv, " ", &word/1)
  end

  defp run([exe | args], dir, env, nil, _opts),
    do: System.cmd(exe, args, cd: dir, env: env, stderr_to_stdout: true)

  defp run(argv, dir, env, host, opts) do
    ssh = Keyword.get(opts, :ssh, "ssh")
    args = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, remote(dir, env, argv)]

    case System.cmd(ssh, args, stderr_to_stdout: true) do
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
  (`gates/FR-035`). A red whose JSON lines name no failing step takes its
  findings from the gate's summary line, else from a compile failure, else
  ends `environment: :harness` with the output's tail (`coding-loop/FR-525`).
  """
  @spec parse(String.t(), non_neg_integer()) :: map()
  def parse(out, status) do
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
      if findings == [] and status != 0 and environment == nil,
        do: unnamed(out),
        else: {findings, environment}

    names = findings |> Enum.map(& &1.step) |> Enum.uniq()

    check = %{
      passed: status == 0 and names == [],
      gaming: Enum.any?(names, &(&1 in @gaming)),
      findings: findings,
      failing: names,
      environment: environment
    }

    if environment == :harness, do: Map.put(check, :tail, tail(out)), else: check
  end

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

  defp unnamed(out) do
    lines = out |> String.replace(@ansi, "") |> String.split("\n")

    case lines |> Enum.flat_map(&summarized/1) |> List.last() do
      names when is_list(names) ->
        {Enum.map(names, &agent_finding(&1, printed(lines, &1))), nil}

      nil ->
        if Regex.match?(@compile_failed, out),
          do: {[agent_finding("compile", tail(out))], nil},
          else: {[], :harness}
    end
  end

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
    "build race" => :build_race
  }
  @tempfail 75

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
