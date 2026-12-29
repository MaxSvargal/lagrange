defmodule Mix.Tasks.Gatehouse.Coverage.Record do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Records which repository modules each test file executes"
  @moduledoc """
  Runs every lane of `mix gatehouse.lanes --full` with coverage recording on
  (`testing/FR-1381`), merges the part each test VM wrote and writes the map
  beside the pass store as `coverage-map.etf`.

      mix gatehouse.coverage.record            # writes the map
      mix gatehouse.coverage.record --publish  # also moves refs/gatehouse/coverage to it
  """
  use Mix.Task

  alias Gatehouse.Tests.Coverage
  alias Gatehouse.Tests.CoverageRecorder
  alias Gatehouse.Tests.Store

  @impl Mix.Task
  def run(args) do
    {flags, _rest} = OptionParser.parse!(args, strict: [publish: :boolean])
    root = Gatehouse.Config.root()
    store = Store.default(root)
    parts = Store.beside(store, "coverage-parts")
    File.rm_rf!(parts)
    File.mkdir_p!(parts)

    {commit, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)
    commit = String.trim(commit)

    with_env("GATEHOUSE_COVERAGE_DIR", parts, fn ->
      Mix.Task.run("gatehouse.lanes", ["--full"])
    end)

    map = parts |> CoverageRecorder.assemble() |> Map.put(:commit, commit)
    path = Store.beside(store, "coverage-map.etf")
    File.write!(path, :erlang.term_to_binary(map, [:compressed]))

    Mix.shell().info(
      "coverage map of #{commit}: #{map_size(map.tests)} test files, " <>
        "#{map_size(map.load)} load sets -> #{path}"
    )

    if flags[:publish] do
      sha = Coverage.publish(root, commit, map)
      Mix.shell().info("refs/gatehouse/coverage -> #{sha}")
    end
  end

  defp with_env(name, value, fun) do
    previous = System.get_env(name)
    System.put_env(name, value)

    try do
      fun.()
    after
      if previous, do: System.put_env(name, previous), else: System.delete_env(name)
    end
  end
end
