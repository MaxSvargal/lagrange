defmodule LagrangeTestKit.StartSplitTest do
  @moduledoc """
  `LagrangeTestKit.start/1` runs its steps in one order: the reaper, the tier banner and
  the network guard before ExUnit starts, then the Mix shell, the run's own storage
  folder and the `after:` function, and the watchdog's suite end before the folder
  is removed. The kit's own suite fails when a step is missing, not when two trade places, so
  this test records the order through stubbed seams in a fresh node, where `start/1`
  cannot disturb the running suite.
  """
  use ExUnit.Case, async: true
  # guards: the order of the steps `LagrangeTestKit.start/1` runs

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @code ~S"""
  {:ok, _} = Application.ensure_all_started(:mix)

  defmodule Probe do
    def step(name, detail \\ ""), do: IO.puts("step #{name} #{detail}")
    def exunit?, do: Process.whereis(ExUnit.Server) != nil
  end

  defmodule Reaper do
    def reap_stale!, do: (Probe.step("reap", "exunit=#{Probe.exunit?()}"); [])
  end

  defmodule Guard do
    def install(opts), do: Probe.step("guard", "excluded=#{length(opts[:excluded])} exunit=#{Probe.exunit?()}")
  end

  defmodule Watchdog do
    use GenServer
    def init(opts), do: {:ok, opts}
    def handle_cast(_event, state), do: {:noreply, state}

    def after_suite(_result) do
      folder = Application.get_env(:kit_probe, :store)[:root]
      Probe.step("watchdog", "folder=#{File.dir?(folder)}")
    end
  end

  root = System.fetch_env!("PROBE_ROOT")

  LagrangeTestKit.start(
    reaper: Reaper,
    guard: Guard,
    watchdog: Watchdog,
    storage: {:kit_probe, :store, root},
    exunit: [autorun: false],
    after: fn ->
      folder = Application.get_env(:kit_probe, :store)[:root]

      Probe.step(
        "after",
        "shell=#{inspect(Mix.shell())} folder=#{File.dir?(folder)} " <>
          "exclude=#{length(ExUnit.configuration()[:exclude])}"
      )
    end
  )

  Probe.step("started")
  ExUnit.run()
  Probe.step("ran")
  """

  test "the steps run in their order, around ExUnit's start and the suite's end", %{
    tmp_dir: dir
  } do
    excluded = length(LagrangeTestKit.exclusions([], System.get_env()))

    assert steps(dir) == [
             "reap exunit=false",
             "guard excluded=#{excluded} exunit=false",
             "after shell=LagrangeTestKit.Shell folder=true exclude=#{excluded}",
             "started",
             "watchdog folder=true",
             "ran"
           ]
  end

  defp steps(dir) do
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.join(work, "test"))
    libs = Path.join(Mix.Project.build_path(), "lib")

    {output, 0} =
      System.cmd("elixir", ["-e", @code],
        cd: work,
        env: [{"ERL_LIBS", libs}, {"PROBE_ROOT", Path.join(dir, "store")}, {"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    for "step " <> step <- String.split(output, "\n"), do: String.trim_trailing(step)
  end
end
