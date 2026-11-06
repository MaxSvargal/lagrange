defmodule Mix.Tasks.Gatehouse.Openspec.Person do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Lists the decisions that belong to the person"
  @moduledoc """
  Prints the open person items of the `.gatehouse.exs` root, grouped by
  type, as `Gatehouse.OpenSpec.PersonQueue.items/2` derives them
  (`verification/FR-1065`). Each item carries a stable id, its anchor, the
  reason, the anchor's recommendation and one command. `--within DAYS`
  (90) bounds the debt rows listed as a deadline. A run on the default
  window appends a `person_item` event for each item opened or closed
  since the last (`coding-loop/FR-169`); it writes no other file.

      mix gatehouse.openspec.person
      mix gatehouse.openspec.person --json
      mix gatehouse.openspec.person --within 30
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.PersonQueue

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [json: :boolean, within: :integer])

    {text, recorded} =
      PersonQueue.run(Gatehouse.Config.root(),
        within: opts[:within],
        format: if(opts[:json], do: :json, else: :text)
      )

    with {:error, line} <- recorded, do: Mix.shell().error(line)
    Mix.shell().info(text)
  end
end
