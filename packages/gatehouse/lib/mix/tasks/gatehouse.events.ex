defmodule Mix.Tasks.Gatehouse.Events do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Writes the lane context file and reads the event file"
  @moduledoc """
  The event file of `Gatehouse.Events` (`verification/FR-1127`).

      mix gatehouse.events context --change C --task T --actor A --model M --effort E
  """
  use Mix.Task

  alias Gatehouse.Events

  @impl Mix.Task
  def run(["context" | args]) do
    path = Events.write_context(File.cwd!(), args)
    Mix.shell().info("lane context: #{path}")
  end

  def run(_args),
    do: Mix.raise("usage: mix gatehouse.events context|count|exclude|compact|import")
end
