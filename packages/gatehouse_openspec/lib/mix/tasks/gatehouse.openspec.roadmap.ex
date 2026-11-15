defmodule Mix.Tasks.Gatehouse.Openspec.Roadmap do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the roadmap derived from change metadata"
  @moduledoc """
  Prints the roadmap of the `.gatehouse.exs` root: each open change in its
  wave with its state, the archived changes, and each configured milestone,
  as `Gatehouse.OpenSpec.Roadmap.build/3` derives them. It writes no file.

  `--chains` prints the dependency-chain figures instead
  (`verification/FR-1295`, `Gatehouse.OpenSpec.Chains`); `--rule archived`
  reads a dependency as met only when it is archived, as before
  `verification/FR-1293`.

      mix gatehouse.openspec.roadmap
      mix gatehouse.openspec.roadmap --json
      mix gatehouse.openspec.roadmap --markdown
      mix gatehouse.openspec.roadmap --chains [--rule met|archived] [--json]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Chains, Roadmap}

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [json: :boolean, markdown: :boolean, chains: :boolean, rule: :string]
      )

    rule =
      case opts[:rule] || "met" do
        "met" -> :met
        "archived" -> :archived
        other -> Mix.raise("--rule takes met or archived, not #{other}")
      end

    roadmap = Roadmap.build(Gatehouse.Config.root(), nil, rule: rule)

    cond do
      opts[:chains] and opts[:json] -> roadmap |> Chains.figures(rule) |> JSON.encode!()
      opts[:chains] -> roadmap |> Chains.figures(rule) |> Chains.render()
      opts[:json] -> Roadmap.render(roadmap, :json)
      opts[:markdown] -> Roadmap.render(roadmap, :markdown)
      true -> Roadmap.render(roadmap, :text)
    end
    |> Mix.shell().info()
  end
end
