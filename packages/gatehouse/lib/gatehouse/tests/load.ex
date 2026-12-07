defmodule Gatehouse.Tests.Load do
  @moduledoc """
  Runs a test file, or the test at a line, N times under fresh seeds beside
  CPU-bound OS processes (`testing/FR-1047`), for `mix gatehouse.flake`.

  Each load process is a shell that starts a busy loop and waits for its
  standard input to close, then kills the loop. The shells are ports owned
  by the calling process, so the loops end when the run returns, raises or
  is killed, and when the VM itself exits.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Tests.SuiteChecks

  @load_script "while :; do :; done & echo $!; cat >/dev/null; kill $!"

  @typedoc """
  One run: its seed, the `mix test` exit status, the failed tests as
  `SuiteChecks.failures/1` reads them, and the output's last lines.
  """
  @type run :: %{
          seed: pos_integer(),
          status: non_neg_integer(),
          failures: [map()],
          tail: String.t()
        }

  @doc """
  Runs `path` (a test file, `file:line` or a test directory) `:repeat` times
  in the package it belongs to, beside `:load` busy processes per online
  scheduler (`count/1`), and returns:

    * `:dir` - the package directory, the nearest one above `path` with a `mix.exs`;
    * `:load` - the number of load processes;
    * `:runs` - one `t:run/0` per run, in order;
    * `:tests` - each test that failed in some run: `test` and `file` as
      ExUnit prints them, `name` its full name without the module, `failed`
      the number of runs it failed in.

  `:root` names the checkout whose `deps/` the run uses when it has one
  (default `Gatehouse.Config.root/0`). `:progress` receives `{:load, os_pids}`
  once the load runs, then `{:run, index, seed, run}` as each run ends. `:env` adds
  `{name, value}` pairs to each run (`GATEHOUSE_TEST_PASSES` turns the recorder on), and `:runner`
  (`fn dir, target, seed, env -> t:run/0`) stands in for the `mix test` of each run.
  """
  @spec run(String.t(), keyword()) :: %{
          dir: Path.t(),
          load: non_neg_integer(),
          runs: [run()],
          tests: [map()]
        }
  def run(path, opts) do
    repeat = Keyword.fetch!(opts, :repeat)
    count = count(Keyword.fetch!(opts, :load))
    progress = Keyword.get(opts, :progress, fn _event -> :ok end)
    {file, line} = split_line(path)
    dir = package_dir!(file)
    target = Path.relative_to(Path.expand(file), dir) <> line

    env =
      env(dir, Keyword.get_lazy(opts, :root, &Gatehouse.Config.root/0)) ++
        Keyword.get(opts, :env, [])

    runner = Keyword.get(opts, :runner, &run_once/4)
    seeds = Enum.take(Stream.uniq(Stream.repeatedly(fn -> :rand.uniform(999_999) end)), repeat)

    load = start_load(count)

    try do
      progress.({:load, Enum.flat_map(load, &elem(&1, 1))})

      runs =
        for {seed, index} <- Enum.with_index(seeds, 1) do
          run = runner.(dir, target, seed, env)
          progress.({:run, index, seed, run})
          run
        end

      %{dir: dir, load: count, runs: runs, tests: tests(runs)}
    after
      stop_load(load)
    end
  end

  @doc "The load processes `load` per online scheduler starts, rounded to whole processes."
  @spec count(number()) :: non_neg_integer()
  def count(load), do: round(load * System.schedulers_online())

  @doc "Whether a run failed: a non-zero exit or a failed test."
  @spec failed?(run()) :: boolean()
  def failed?(run), do: run.status != 0 or run.failures != []

  defp split_line(path) do
    case Regex.run(~r/\A(.+?)(:\d+)\z/, path) do
      [_, file, line] -> {file, line}
      nil -> {path, ""}
    end
  end

  defp package_dir!(file) do
    start = Path.expand(file)

    find_package(if File.dir?(start), do: start, else: Path.dirname(start)) ||
      Mix.raise("mix gatehouse.flake: no mix.exs above #{file}")
  end

  defp find_package(dir) do
    cond do
      File.regular?(Path.join(dir, "mix.exs")) -> dir
      Path.dirname(dir) == dir -> nil
      true -> find_package(Path.dirname(dir))
    end
  end

  defp env(dir, root) do
    deps = Path.join(Path.expand(root), "deps")

    if dir != Path.expand(root) and File.dir?(deps),
      do: [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", deps}],
      else: [{"MIX_ENV", "test"}]
  end

  defp run_once(dir, target, seed, env) do
    {out, status} =
      System.cmd("mix", ["test", "--seed", to_string(seed), target],
        cd: dir,
        env: env,
        stderr_to_stdout: true
      )

    failures = if SuiteChecks.ran?(out), do: SuiteChecks.failures(out), else: []
    tail = out |> String.split("\n") |> Enum.take(-20) |> Enum.join("\n")
    %{seed: seed, status: status, failures: failures, tail: tail}
  end

  defp tests(runs) do
    runs
    |> Enum.flat_map(fn run -> Enum.uniq_by(run.failures, & &1.test) end)
    |> Enum.group_by(&{&1.test, &1.file})
    |> Enum.map(fn {{test, file}, failed} ->
      %{test: test, file: file, name: full_name(test), failed: length(failed)}
    end)
    |> Enum.sort_by(& &1.test)
  end

  defp full_name(test) do
    case Regex.run(~r/\A(.+) \([^()]+\)\z/s, test) do
      [_, name] -> name
      nil -> test
    end
  end

  defp start_load(count) do
    sh = System.find_executable("sh")

    ports =
      for _ <- 1..count//1 do
        Port.open({:spawn_executable, sh}, [
          :binary,
          args: ["-c", @load_script, "gatehouse-flake-load"]
        ])
      end

    for port <- ports do
      {:os_pid, shell} = Port.info(port, :os_pid)

      receive do
        {^port, {:data, data}} -> {port, [to_string(shell), String.trim(data)]}
      end
    end
  end

  defp stop_load([]), do: :ok

  defp stop_load(load) do
    loops = for {_port, [_shell, loop]} <- load, do: loop
    for {port, _pids} <- load, do: Port.close(port)
    System.cmd("kill", ["-9" | loops], stderr_to_stdout: true)
    :ok
  end
end
