defmodule Mix.Tasks.Gatehouse.Ladder do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks the project's gate ladder"
  @moduledoc """
  `mix gatehouse.ladder --check` fails on a `mix.exs` that loads gate code
  with `Code.require_file`, naming each line (`gates/FR-058`): a gate alias
  takes its seat through `["gatehouse.door <rung>", "gatehouse.run <rung>"]`,
  which needs no code loaded before the project compiles.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {_opts, _rest} = OptionParser.parse!(argv, strict: [check: :boolean])
    check!("mix.exs")
  end

  @doc false
  @spec check!(Path.t()) :: :ok
  def check!(mix_exs) do
    findings =
      for {line, number} <- mix_exs |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          line =~ ~r/^\s*Code\.require_file\(/,
          do:
            "mix.exs:#{number}: loads gate code with Code.require_file; " <>
              "take the seat with the `gatehouse.door` alias form instead"

    case findings do
      [] ->
        Mix.shell().info("gatehouse.ladder: clean")

      _ ->
        Mix.raise("gatehouse.ladder:\n" <> Enum.join(findings, "\n"))
    end
  end
end
