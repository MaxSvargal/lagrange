defmodule Mix.Tasks.Gatehouse.Openspec.Person do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Lists the decisions that belong to the person"
  @moduledoc """
  Prints the open person items of the `.gatehouse.exs` root, grouped by
  type, as `Gatehouse.OpenSpec.PersonQueue.items/2` derives them
  (`verification/FR-1065`). Each item carries a stable id, its anchor, the
  reason, the anchor's recommendation and one command. `--within DAYS`
  (90) bounds the debt rows listed as a deadline. It writes no file.

      mix gatehouse.openspec.person
      mix gatehouse.openspec.person --json
      mix gatehouse.openspec.person --within 30
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.PersonQueue

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [json: :boolean, within: :integer])

    Gatehouse.Config.root()
    |> PersonQueue.items(within: opts[:within] || 90)
    |> PersonQueue.render(if(opts[:json], do: :json, else: :text))
    |> Mix.shell().info()
  end
end
