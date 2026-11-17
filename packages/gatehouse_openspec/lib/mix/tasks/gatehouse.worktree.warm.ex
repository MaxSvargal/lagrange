defmodule Mix.Tasks.Gatehouse.Worktree.Warm do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Warms a worktree's deps and build from a sibling"
  @moduledoc """
  Creates or refreshes the `deps/` and `_build/` of the land or lane worktree
  DIR (default the current one) from the sibling worktree or main checkout
  SIBLING (default the repository's main checkout) when their `mix.lock` files
  are equal, repairs the links of `_build/*/lib/*/`, builds only the
  dependencies whose artifact is missing, and writes the once-per-lock stamp.
  A different lock falls back to a cold preparation. It changes no tracked file
  and no git state (`testing/FR-1326`).

      mix gatehouse.worktree.warm [DIR] [--from SIBLING]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Warm

  @usage "usage: mix gatehouse.worktree.warm [DIR] [--from SIBLING]"

  @impl Mix.Task
  def run(argv) do
    {opts, args, invalid} = OptionParser.parse(argv, strict: [from: :string])
    for {option, _} <- invalid, do: Mix.raise("unknown option #{option}; " <> @usage)

    dir =
      case args do
        [] -> Gatehouse.Config.root()
        [dir] -> dir
        _ -> Mix.raise(@usage)
      end

    case Warm.warm(dir, from: opts[:from], mix: System.find_executable("mix")) do
      {:ok, %{copied: copied, compiled: compiled}} ->
        Mix.shell().info(
          "#{Path.expand(dir)}: " <>
            if(copied, do: "warmed", else: "already warm") <>
            if(compiled == [], do: "", else: ", built " <> Enum.join(compiled, ", "))
        )

      {:error, message} ->
        Mix.raise("gatehouse.worktree.warm: " <> message)
    end
  end
end
