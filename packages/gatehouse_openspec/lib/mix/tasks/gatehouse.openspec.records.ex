defmodule Mix.Tasks.Gatehouse.Openspec.Records do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Checks every task record's path across the archive"
  @moduledoc """
  Reads every `tasks.md` under the OpenSpec `changes/`, archive included,
  and prints each ticked task's `tick_requires:` note whose path no longer
  exists (`verification/FR-1398`). Exits 1 when any record is dead. No
  commit gate runs it; run it on demand or from a weekly unit.

      mix gatehouse.openspec.records
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.TaskLedger

  @impl Mix.Task
  def run(_argv) do
    dead = TaskLedger.records(Gatehouse.Config.root())

    for {file, line, label, path} <- dead,
        do: Mix.shell().info("#{file}:#{line}: #{label} names #{path}, which does not exist")

    if dead != [], do: exit({:shutdown, 1})
  end
end
