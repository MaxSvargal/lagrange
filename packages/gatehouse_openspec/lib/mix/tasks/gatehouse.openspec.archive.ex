defmodule Mix.Tasks.Gatehouse.Openspec.Archive do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Archives a change with its archive index row and obligation lock rows"
  @moduledoc """
  Runs `openspec archive CHANGE --yes`, then writes the archive index and,
  when `openspec: [lock:]` is set, the obligation lock
  (`verification/FR-1301`). A refused archive exits non-zero with the
  refusal and writes neither.

      mix gatehouse.openspec.archive CHANGE
  """
  use Mix.Task

  @impl Mix.Task
  def run([change]) do
    case Gatehouse.OpenSpec.Archive.run(Gatehouse.Config.root(), change) do
      :ok -> Mix.shell().info("#{change}: archived")
      {:error, output} -> Mix.raise(output)
    end
  end

  def run(_argv), do: Mix.raise("usage: mix gatehouse.openspec.archive CHANGE")
end
