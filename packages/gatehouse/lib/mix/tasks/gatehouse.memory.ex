defmodule Mix.Tasks.Gatehouse.Memory do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints or records each gate step's peak memory"
  @moduledoc """
  The last gate run's peak memory per step against the `memory:` baseline
  (`verification/FR-905`):

      mix gatehouse.memory           # prints last run and baseline
      mix gatehouse.memory --write   # records the last run, keeps unmeasured rows, drops stale ones
  """
  use Mix.Task

  alias Gatehouse.{Config, Memory}

  @impl Mix.Task
  def run(argv) do
    root = Config.root()
    accepted = Memory.accepted(root)
    last = Memory.last(root)

    case {"--write" in argv, Memory.baseline(root)} do
      {true, nil} ->
        Mix.raise("gatehouse.memory: .gatehouse.exs names no memory: [baseline: ...]")

      {true, path} ->
        file = Path.join(root, path)
        text = if File.regular?(file), do: File.read!(file), else: Memory.render(%{})
        File.write!(file, Memory.rewrite(text, last, Memory.steps(Config.read(root))))
        Mix.shell().info("gatehouse.memory: #{map_size(last)} rows recorded in #{path}")

      {false, _} ->
        for {name, mb} <- Enum.sort(last),
            do: Mix.shell().info("#{name}\t#{mb} MB\tbaseline #{accepted[name] || "-"}")
    end
  end
end
