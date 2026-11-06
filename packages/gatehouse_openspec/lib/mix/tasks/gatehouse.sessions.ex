defmodule Mix.Tasks.Gatehouse.Sessions do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Records each agent's cost, reliability and person waits from its transcript"
  @moduledoc """
  Reads the agent harness's transcripts for this checkout into
  `agent_usage`, `agent_reliability` and person `wait` events, by
  `Gatehouse.OpenSpec.Sessions.ingest/2` (`coding-loop/FR-168` to
  `FR-170`). A second run adds only what grew.

      mix gatehouse.sessions ingest
      mix gatehouse.sessions ingest --dir ~/.claude/projects
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Sessions

  @impl Mix.Task
  def run(["ingest" | args]) do
    {opts, [], []} = OptionParser.parse(args, strict: [dir: :string])
    opts = [env: System.get_env()] ++ if(opts[:dir], do: [dir: Path.expand(opts[:dir])], else: [])

    case Sessions.ingest(Gatehouse.Config.root(), opts) do
      {:ok, counts} ->
        Mix.shell().info(
          "sessions: #{counts.usage} usage, #{counts.reliability} reliability and " <>
            "#{counts.waits} wait events from #{counts.agents} agents"
        )

      {:error, line} ->
        Mix.raise(line)
    end
  end

  def run(_args), do: Mix.raise("usage: mix gatehouse.sessions ingest [--dir DIR]")
end
