defmodule Mix.Tasks.Gatehouse.Sessions do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Records each agent's token use and price from the harness transcripts"
  @moduledoc """
  Reads the agent harness's transcripts for this checkout into
  `agent_usage` events, by `Gatehouse.OpenSpec.Sessions.ingest/2`
  (`coding-loop/FR-168`). A second run adds only what grew.

      mix gatehouse.sessions ingest
      mix gatehouse.sessions ingest --dir ~/.claude/projects
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Sessions

  @impl Mix.Task
  def run(["ingest" | args]) do
    {opts, [], []} = OptionParser.parse(args, strict: [dir: :string])
    opts = if opts[:dir], do: [dir: Path.expand(opts[:dir])], else: []

    case Sessions.ingest(Gatehouse.Config.root(), opts) do
      {:ok, %{events: events, agents: agents}} ->
        Mix.shell().info("sessions: #{events} events from #{agents} agents")

      {:error, line} ->
        Mix.raise(line)
    end
  end

  def run(_args), do: Mix.raise("usage: mix gatehouse.sessions ingest [--dir DIR]")
end
