defmodule Gatehouse.Mutation.Runner do
  @moduledoc """
  Runs planned mutants (`verification/FR-023`, `verification/FR-028`): the
  test files whose closure holds the mutated file, a baseline run first,
  then each mutant loaded over the original through `GATEHOUSE_MUTANT`, in its
  own process group under a timeout, side by side up to `jobs:`. The
  source tree is never written.
  """

  alias Gatehouse.Mutation.{Mutant, Scope}

  @invalid_status 97
  @kill_grace 10_000
  @baseline_timeout 1_800_000
  @log_limit 200_000

  @wrapper ~S"""
  set -m
  "$@" &
  child=$!
  echo "$child" > "$MUTATION_PIDFILE"
  wait "$child"
  """

  @spec run([Mutant.t()], Path.t(), keyword()) :: [Mutant.t()]
  def run([], _root, _opts), do: []

  def run(mutants, root, opts) do
    work = Path.join(System.tmp_dir!(), "gatehouse-mutate-#{System.unique_integer([:positive])}")
    File.mkdir_p!(work)

    try do
      graph = Gatehouse.Tests.Closure.build(root, Keyword.take(opts, [:ports]))

      mutants
      |> Enum.group_by(& &1.file)
      |> Enum.flat_map(fn {file, file_mutants} ->
        tests = graph |> Gatehouse.Tests.Closure.affected_in([file]) |> Enum.map(&elem(&1, 0))

        prepare(
          file,
          file_mutants,
          Enum.sort(Enum.uniq(tests)),
          root,
          work,
          Keyword.put(opts, :settings, graph.settings)
        )
      end)
      |> Task.async_stream(&finish(&1, root, work, opts),
        max_concurrency: jobs(opts),
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, mutant} -> mutant end)
      |> Enum.sort_by(&{&1.file, &1.line, &1.id})
    after
      File.rm_rf(work)
    end
  end

  defp jobs(opts), do: opts[:jobs] || max(div(System.schedulers_online(), 2), 2)

  defp prepare(_file, mutants, [], _root, _work, _opts),
    do: Enum.map(mutants, &{:done, %{&1 | outcome: :uncovered, tests: []}})

  defp prepare(file, mutants, tests, root, work, opts) do
    groups = Enum.group_by(tests, &Gatehouse.Tests.Closure.app_dir(&1, opts[:settings]))
    log = Path.join([root, "_build", "mutation", "baseline-#{Path.basename(file, ".ex")}.log"])
    started = System.monotonic_time(:millisecond)

    baseline =
      Enum.reduce_while(groups, {:ok, %{}}, fn {app, app_tests}, {:ok, kept} ->
        env = base_env(root, app, work, opts)

        case baseline(root, app, app_tests, env, baseline_timeout(opts), work, log) do
          {:ok, []} -> {:cont, {:ok, kept}}
          {:ok, tests} -> {:cont, {:ok, Map.put(kept, app, tests)}}
          {:red, why} -> {:halt, {:red, why}}
        end
      end)

    elapsed = System.monotonic_time(:millisecond) - started
    timeout = opts[:timeout] || max(10 * elapsed, 30_000)

    case baseline do
      {:ok, kept} when map_size(kept) == 0 ->
        Enum.map(mutants, &{:done, %{&1 | outcome: :uncovered, tests: []}})

      {:ok, kept} ->
        quoted = Scope.quoted!(root, file)
        tests = kept |> Map.values() |> List.flatten() |> Enum.sort()
        Enum.map(mutants, &{:run, %{&1 | tests: tests}, kept, quoted, timeout})

      {:red, why} ->
        Enum.map(mutants, &{:done, %{&1 | outcome: :not_run, tests: tests, log: why}})
    end
  end

  defp baseline_timeout(opts), do: opts[:baseline_timeout] || @baseline_timeout

  defp baseline(root, app, tests, env, timeout, work, log) do
    case exec(root, app, tests, env, timeout, work, nil) do
      {:exit, 0, _out} ->
        {:ok, tests}

      {:exit, status, out} ->
        write_log(log, out)

        case failed(out, app, tests) do
          [] ->
            {:red, "#{app} exited #{status}, log #{log}"}

          flaky ->
            case exec(root, app, flaky, env, timeout, work, nil) do
              {:exit, 0, _out} ->
                IO.puts(
                  :stderr,
                  "mutate: #{Enum.join(flaky, ", ")} failed in the full baseline and " <>
                    "passed alone; left out of this file's mutant runs (log #{log})"
                )

                {:ok, tests -- flaky}

              _still_red ->
                {:red, "#{app} exited #{status}, log #{log}"}
            end
        end

      {:timeout, out} ->
        write_log(log, out)
        {:red, "#{app} timed out, log #{log}"}
    end
  end

  defp failed(out, app, tests) do
    ~r/^\s+(test\/\S+_test\.exs):\d+/m
    |> Regex.scan(out, capture: :all_but_first)
    |> Enum.map(&Gatehouse.Tests.Settings.in_app(app, hd(&1)))
    |> Enum.uniq()
    |> Enum.filter(&(&1 in tests))
  end

  defp finish({:done, mutant}, _root, _work, _opts), do: mutant

  defp finish({:run, mutant, groups, quoted, timeout}, root, work, opts) do
    dir = Path.join(work, "m#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    prelude = write_prelude(dir, root, mutant, quoted)
    catch_path = Path.join(dir, "catch.json")

    env = fn app ->
      [
        {"GATEHOUSE_MUTANT", prelude},
        {"GATEHOUSE_MUTANT_CATCH", catch_path},
        {"TMPDIR", Path.join(dir, "tmp")}
        | base_env(root, app, dir, opts)
      ]
    end

    File.mkdir_p!(Path.join(dir, "tmp"))

    Enum.reduce_while(groups, %{mutant | outcome: :survived}, fn {app, app_tests}, acc ->
      case exec(root, app, app_tests, env.(app), timeout, dir, 1) do
        {:exit, 0, _out} ->
          {:cont, acc}

        {:exit, @invalid_status, out} ->
          {:halt, %{acc | outcome: :invalid, log: tail(out)}}

        {:exit, _status, out} ->
          {:halt,
           %{acc | outcome: :killed, caught_by: caught(catch_path, mutant), log: tail(out)}}

        {:timeout, out} ->
          {:halt, %{acc | outcome: :timeout, log: tail(out)}}
      end
    end)
  end

  defp write_prelude(dir, root, %Mutant{patch: {meta, clause}, file: file}, quoted) do
    mutated =
      Macro.prewalk(quoted, fn
        {kind, ^meta, _} when kind in [:def, :defp] -> clause
        node -> node
      end)

    etf = Path.join(dir, "mutant.etf")
    File.write!(etf, :erlang.term_to_binary(mutated))
    prelude = Path.join(dir, "mutant.exs")
    catch_module = Path.expand("catch.ex", __DIR__)

    File.write!(prelude, """
    Code.put_compiler_option(:ignore_module_conflict, true)
    Code.require_file(#{inspect(catch_module)})

    try do
      #{inspect(etf)}
      |> File.read!()
      |> :erlang.binary_to_term()
      |> Code.compile_quoted(#{inspect(Path.join(root, file))})
    rescue
      error ->
        IO.puts(:stderr, "mutant does not compile: " <> Exception.message(error))
        System.halt(#{@invalid_status})
    end

    ExUnit.configure(
      formatters: Application.get_env(:ex_unit, :formatters, [ExUnit.CLIFormatter]) ++
        [Gatehouse.Mutation.Catch]
    )
    """)

    prelude
  end

  defp caught(path, mutant) do
    with {:ok, body} <- File.read(path),
         {:ok, %{"file" => file, "line" => line, "test" => test}} <- JSON.decode(body) do
      %{file: relative_test(file, mutant.tests), line: line, test: test}
    else
      _ -> nil
    end
  end

  defp relative_test(file, tests),
    do: Enum.find(tests, file, &String.ends_with?(file, "/" <> &1))

  defp base_env(root, app, dir, opts) do
    (opts[:env] || []) ++
      [
        {"MIX_ENV", "test"},
        {"MUTATION_PIDFILE", Path.join(dir, "pid-#{System.unique_integer([:positive])}")},
        {"GATEHOUSE_TEST_PASSES", false},
        {"MIX_BUILD_PATH", false},
        {"MIX_BUILD_ROOT", false},
        {"MIX_EXS", false},
        {"MIX_LOCKFILE", false},
        {"MIX_DEPS_PATH", deps_path(root, app)}
      ]
  end

  defp deps_path(root, app) do
    deps = Path.join(root, "deps")
    if File.dir?(deps) and not File.dir?(Path.join([root, app, "deps"])), do: deps, else: false
  end

  defp exec(root, app, tests, env, timeout, _dir, max_failures) do
    mix = System.find_executable("mix") || raise "mix is not on PATH"
    files = if app == "", do: tests, else: Enum.map(tests, &Path.relative_to(&1, app))
    pidfile = env |> List.keyfind("MUTATION_PIDFILE", 0) |> elem(1)

    port =
      Port.open({:spawn_executable, "/bin/sh"}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        :hide,
        cd: Path.join(root, app),
        env: Enum.map(env, fn {k, v} -> {to_charlist(k), v && to_charlist(v)} end),
        args: ["-c", @wrapper, "sh", mix, "test" | limit(max_failures) ++ files]
      ])

    deadline = System.monotonic_time(:millisecond) + timeout
    collect(port, pidfile, deadline, [])
  end

  defp limit(nil), do: []
  defp limit(n), do: ["--max-failures", Integer.to_string(n)]

  defp collect(port, pidfile, deadline, out) do
    wait = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, data}} -> collect(port, pidfile, deadline, [out | data])
      {^port, {:exit_status, status}} -> {:exit, status, IO.iodata_to_binary(out)}
    after
      wait ->
        signal(pidfile, "TERM")

        case drain(port, @kill_grace, out) do
          {:exited, out} ->
            {:timeout, out}

          {:running, out} ->
            signal(pidfile, "KILL")
            {_, out} = drain(port, @kill_grace, out)
            {:timeout, out}
        end
    end
  end

  defp drain(port, wait, out) do
    receive do
      {^port, {:data, data}} -> drain(port, wait, [out | data])
      {^port, {:exit_status, _}} -> {:exited, IO.iodata_to_binary(out)}
    after
      wait -> {:running, IO.iodata_to_binary(out)}
    end
  end

  defp signal(pidfile, signal) do
    with {:ok, body} <- File.read(pidfile),
         {:ok, group} <- group_target(body) do
      System.cmd("kill", ["-#{signal}", group], stderr_to_stdout: true)
    end
  end

  @doc false
  # The process group a pid file names, as `kill` takes it. `kill -1` signals
  # every process the user owns and `kill -0` the caller's own group, so a
  # pid file that holds 0 or 1 (or less) names no group and nothing is signalled.
  @spec group_target(String.t()) :: {:ok, String.t()} | :refuse
  def group_target(body) do
    case Integer.parse(String.trim(body)) do
      {pid, ""} when pid > 1 -> {:ok, "-#{pid}"}
      _ -> :refuse
    end
  end

  defp write_log(log, out) do
    File.mkdir_p!(Path.dirname(log))
    File.write!(log, out)
  end

  defp tail(out) when byte_size(out) > @log_limit,
    do: binary_part(out, byte_size(out) - @log_limit, @log_limit)

  defp tail(out), do: out
end
