defmodule LagrangeTestKit.Watchdog do
  @moduledoc """
  A wall clock over the whole run (`testing/FR-922`), as an ExUnit formatter,
  because `:timeout` does not bound `setup_all` and `trace: true` sets every
  timeout to `:infinity`. A run with no test event for the ceiling prints what
  each open module is doing and halts. A running test's larger `timeout` holds
  it off.

  The ceiling is 900 000 ms, or 1 800 000 ms when `:integration_cli` is on,
  scaled by the host load (`testing/FR-1486`) so it stays above the scaled
  test timeouts.
  `LAGRANGE_TEST_SILENCE_MS` overrides it for one run and `0` turns it off.

  It also times each test file (`testing/FR-014`): at suite end it writes
  `_build/test/timing/<app><partition>.json`, `%{"wall_ms", "files" => [%{"file",
  "ms", "slow"}]}`, and `after_suite/1` reads it with `Gatehouse.Tests.Speed`.
  """

  use GenServer

  @compile {:no_warn_undefined, Gatehouse.Tests.Speed}

  @default_silence_ms 900_000
  @cli_silence_ms 1_800_000

  @doc false
  @spec silence_ms() :: non_neg_integer()
  def silence_ms do
    case System.get_env("LAGRANGE_TEST_SILENCE_MS") do
      nil -> default_silence_ms()
      value -> String.to_integer(value)
    end
  end

  @doc false
  @spec default_silence_ms() :: pos_integer()
  def default_silence_ms do
    base =
      if LagrangeTestKit.on?(:integration_cli), do: @cli_silence_ms, else: @default_silence_ms

    LagrangeTestKit.Load.scale(base)
  end

  @impl true
  def init(_opts) do
    state = %{silence_ms: silence_ms(), test_ms: nil, timer: nil, running: %{}}
    {:ok, arm(Map.merge(state, %{started: now(), modules: %{}, files: %{}}))}
  end

  @impl true
  def handle_cast({:module_started, module}, state) do
    state = %{state | modules: Map.put(state.modules, module.name, now())}
    {:noreply, arm(doing(state, module.name, "(module setup)"))}
  end

  def handle_cast({:module_finished, module}, state) do
    {started, modules} = Map.pop(state.modules, module.name, now())
    file = Path.relative_to(module.file || "?", File.cwd!())
    slow = slow_reason(module.tags || %{})

    files =
      Map.update(state.files, file, {started, now(), slow}, fn {first, _last, reason} ->
        {min(first, started), now(), reason || slow}
      end)

    running = Map.delete(state.running, module.name)
    {:noreply, arm(%{state | modules: modules, files: files, running: running})}
  end

  def handle_cast({:suite_finished, _times}, state) do
    write_timing(state)
    {:noreply, arm(state)}
  end

  def handle_cast({:test_started, test}, state) do
    test_ms = if is_integer(test.tags[:timeout]), do: test.tags[:timeout]
    {:noreply, arm(doing(%{state | test_ms: test_ms}, test.module, test.name))}
  end

  def handle_cast({:test_finished, test}, state) do
    state =
      doing(%{state | test_ms: nil}, test.module, "(between tests or in its module on_exit)")

    {:noreply, arm(state)}
  end

  def handle_cast(_event, state), do: {:noreply, arm(state)}

  @doc false
  @spec allowed_ms(non_neg_integer(), non_neg_integer() | nil) :: non_neg_integer()
  def allowed_ms(0, _test_ms), do: 0
  def allowed_ms(silence_ms, test_ms), do: max(silence_ms, test_ms || 0)

  @doc false
  @spec slow_reason(map()) :: String.t() | nil
  def slow_reason(tags) do
    tags[:slow] || Enum.find_value(LagrangeTestKit.Tiers.tags(), &(tags[&1] && "the #{&1} tier"))
  end

  @impl true
  def handle_info(:silent_too_long, state) do
    IO.puts(:stderr, """

    ** (#{inspect(__MODULE__)}) no test event for #{allowed_ms(state.silence_ms, state.test_ms)}ms.

    #{report(state)}

    Nothing has finished since. ExUnit's own `:timeout` does not cover
    `setup_all`, and `--trace` (which `--slowest` implies) disables it
    entirely, so this run had no other ceiling. Halting rather than holding
    the machine.

    If the wait was legitimate, raise LAGRANGE_TEST_SILENCE_MS for that run.
    """)

    System.halt(2)
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}

  @doc false
  @spec report(map()) :: String.t()
  def report(%{running: running}) when map_size(running) == 0, do: "No test module is running."

  def report(%{running: running}),
    do:
      "Running:\n" <> (running |> Map.values() |> Enum.sort() |> Enum.map_join("\n", &"  #{&1}"))

  defp doing(state, module, what),
    do: %{state | running: Map.put(state.running, module, "#{inspect(module)} #{what}")}

  @doc false
  @spec timing_path() :: Path.t()
  def timing_path do
    partition = System.get_env("MIX_TEST_PARTITION", "")

    Path.join([
      Mix.Project.build_path(),
      "timing",
      "#{Mix.Project.config()[:app]}#{partition}.json"
    ])
  end

  @doc """
  The post-suite speed check (`testing/FR-014`): prints each file over two
  seconds with no `slow:` reason and, on a whole-app run, a wall clock over
  the app's budget. A finding never fails the run. Without Gatehouse it does
  nothing.
  """
  @spec after_suite(term()) :: :ok
  def after_suite(_result) do
    if Code.ensure_loaded?(Gatehouse.Tests.Speed),
      do: Gatehouse.Tests.Speed.after_suite(File.cwd!(), timing_path(), partial?())

    :ok
  end

  defp partial? do
    config = ExUnit.configuration()

    config[:only_test_ids] != nil or :test in List.wrap(config[:exclude]) or
      timed_files() < length(Path.wildcard("test/**/*_test.exs"))
  end

  defp timed_files do
    case File.read(timing_path()) do
      {:ok, text} -> length(JSON.decode!(text)["files"])
      _ -> 0
    end
  end

  defp write_timing(state) do
    rows =
      for {file, {first, last, slow}} <- Enum.sort(state.files),
          do: %{"file" => file, "ms" => last - first, "slow" => slow}

    path = timing_path()
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, JSON.encode!(%{"wall_ms" => now() - state.started, "files" => rows}))
  end

  defp now, do: System.monotonic_time(:millisecond)

  defp arm(%{silence_ms: 0} = state), do: state

  defp arm(state) do
    if state[:timer], do: Process.cancel_timer(state.timer)
    ms = allowed_ms(state.silence_ms, state[:test_ms])
    %{state | timer: Process.send_after(self(), :silent_too_long, ms)}
  end
end
