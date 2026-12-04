defmodule Mix.Tasks.Gatehouse.Land.Keep do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Keeps a train in flight whose base moved by paths it does not touch"
  @moduledoc """
  Runs `Gatehouse.OpenSpec.Land.Train.keep/4` for a train in flight whose
  base moved from OLD to NEW (`coding-loop/FR-1890`). Each `--entry
  NAME=SHA` is one lane merged into the train. Prints the `flight_kept` row
  and exits 0 when NEW was merged into the train's worktree; prints
  `base moved` and exits 1 when the train must be requeued.

      mix gatehouse.land.keep OLD NEW --worktree PATH --branch BRANCH --entry NAME=SHA...
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Land.Train

  @usage "usage: mix gatehouse.land.keep OLD NEW --worktree PATH --branch BRANCH --entry NAME=SHA..."

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} =
      OptionParser.parse(argv, strict: [worktree: :string, branch: :string, entry: :keep])

    with [old, new] <- args,
         path when is_binary(path) <- opts[:worktree],
         branch when is_binary(branch) <- opts[:branch],
         [_ | _] = merged <- Enum.map(Keyword.get_values(opts, :entry), &entry/1) do
      train = %{worktree: Path.expand(path), branch: branch, merged: merged}

      case Train.keep(Gatehouse.Config.root(), train, {old, new}) do
        {:kept, row} ->
          bases = "#{String.slice(old, 0, 12)} -> #{String.slice(new, 0, 12)}"
          entries = Enum.join(row["entries"], ",")
          Mix.shell().info("flight_kept #{branch}: base #{bases} entries=#{entries}")

        {:requeue, reason} ->
          Mix.shell().error(reason)
          exit({:shutdown, 1})
      end
    else
      _ -> Mix.raise(@usage)
    end
  end

  defp entry(value) do
    case String.split(value, "=", parts: 2) do
      [name, sha] when name != "" and sha != "" -> %{"branch" => name, "head" => sha}
      _ -> Mix.raise(@usage)
    end
  end
end
