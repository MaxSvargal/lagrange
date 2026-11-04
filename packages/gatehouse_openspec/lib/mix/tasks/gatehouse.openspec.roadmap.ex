defmodule Mix.Tasks.Gatehouse.Openspec.Roadmap do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the roadmap derived from change metadata"
  @moduledoc """
  Prints the roadmap of the `.gatehouse.exs` root: each open change in its
  wave with its state, the archived changes, and each configured milestone,
  as `Gatehouse.OpenSpec.Roadmap.build/2` derives them. It writes no file.

      mix gatehouse.openspec.roadmap
      mix gatehouse.openspec.roadmap --json
      mix gatehouse.openspec.roadmap --markdown
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Roadmap

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [json: :boolean, markdown: :boolean])

    format =
      cond do
        opts[:json] -> :json
        opts[:markdown] -> :markdown
        true -> :text
      end

    Gatehouse.Config.root() |> Roadmap.build() |> Roadmap.render(format) |> Mix.shell().info()
  end
end
