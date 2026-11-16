defmodule Mix.Tasks.Gatehouse.Openspec.Roadmap do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the roadmap derived from change metadata"
  @moduledoc """
  Prints the roadmap of the `.gatehouse.exs` root: each open change in its
  wave with its state, the archived changes, and each configured milestone,
  as `Gatehouse.OpenSpec.Roadmap.build/3` derives them. It writes no file but under `--write`.

  `--chains` prints the dependency-chain figures instead
  (`verification/FR-1295`, `Gatehouse.OpenSpec.Chains`); `--rule archived`
  reads a dependency as met only when it is archived, as before
  `verification/FR-1293`. `--chains --write` lowers the two ceiling files
  of `Gatehouse.OpenSpec.Chains.ceiling_files/1` to the figures it prints,
  never raising one; it is the only flag that writes.

      mix gatehouse.openspec.roadmap
      mix gatehouse.openspec.roadmap --json
      mix gatehouse.openspec.roadmap --markdown
      mix gatehouse.openspec.roadmap --chains [--rule met|archived] [--json]
      mix gatehouse.openspec.roadmap --chains --write
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Chains, Roadmap}

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [
          json: :boolean,
          markdown: :boolean,
          chains: :boolean,
          rule: :string,
          write: :boolean
        ]
      )

    rule =
      case opts[:rule] || "met" do
        "met" -> :met
        "archived" -> :archived
        other -> Mix.raise("--rule takes met or archived, not #{other}")
      end

    if opts[:write] && (rule != :met or !opts[:chains]),
      do: Mix.raise("--write takes --chains under the met rule only")

    root = Gatehouse.Config.root()
    roadmap = Roadmap.build(root, nil, rule: rule)
    if opts[:write], do: write(root, Chains.figures(roadmap, rule))

    cond do
      opts[:chains] && opts[:json] -> roadmap |> Chains.figures(rule) |> JSON.encode!()
      opts[:chains] -> roadmap |> Chains.figures(rule) |> Chains.render()
      opts[:json] -> Roadmap.render(roadmap, :json)
      opts[:markdown] -> Roadmap.render(roadmap, :markdown)
      true -> Roadmap.render(roadmap, :text)
    end
    |> Mix.shell().info()
  end

  # verification/FR-1295: the ceilings only fall.
  defp write(root, figures) do
    for {{figure, _file}, row} <-
          Enum.zip(Chains.ceiling_files(root), Chains.write(root, figures)),
        do: Mix.shell().info(Chains.written(row, Chains.value(figures, figure)))
  end
end
