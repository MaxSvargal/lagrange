defmodule Mix.Tasks.Gatehouse.Openspec.Renumber do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Moves a draft change's colliding requirement ids to reserved ones"
  @moduledoc """
  Moves each id the draft CHANGE adds that another change or a spec also
  holds to an id reserved for this branch, in the change and in every file
  the branch added or changed since its merge base with `--base` (default
  the base branch), and prints each move (`verification/FR-1382`). Writes
  files only; the author commits them. A change past draft is refused.

      mix gatehouse.openspec.renumber CHANGE [--base REF]
  """
  use Mix.Task

  @usage "usage: mix gatehouse.openspec.renumber CHANGE [--base REF]"

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} = OptionParser.parse(argv, strict: [base: :string])

    change =
      case args do
        [change] -> change
        _ -> Mix.raise(@usage)
      end

    root = Gatehouse.Config.root()
    base = opts[:base] || Gatehouse.Base.ref(root)

    case Gatehouse.OpenSpec.Renumber.change(root, change, base) do
      {:ok, []} ->
        Mix.shell().info("#{change}: nothing collides")

      {:ok, moves} ->
        Enum.each(moves, fn {from, to} -> Mix.shell().info("#{from} is now #{to}") end)

      {:error, message} ->
        Mix.raise("gatehouse.openspec.renumber: " <> message)
    end
  end
end
