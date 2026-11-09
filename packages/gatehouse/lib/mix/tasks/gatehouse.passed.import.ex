defmodule Mix.Tasks.Gatehouse.Passed.Import do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Records a gate pass proven in another checkout, so a push of it is accepted"
  @moduledoc """
  Copies the `gate` pass recorded for `commit` in a remote checkout's
  `_build/<gate>.passed` into this checkout's record, when the remote tree
  equals this commit's tree and this tree is clean at it (`testing/FR-1111`).
  The row carries a fourth column, `from:<ssh-target>`.

      mix gatehouse.passed.import prepush <commit> --from <ssh-target>:<checkout-path>
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [from: :string])

    with [gate, commit] <- args,
         spec when is_binary(spec) <- opts[:from],
         {:ok, remote} <- Gatehouse.PassImport.parse_remote(spec) do
      case Gatehouse.PassImport.import_pass(gate, commit, remote, Gatehouse.Config.root()) do
        {:ok, message} ->
          Mix.shell().info(message)

        {:error, message} ->
          Mix.shell().error(message)
          exit({:shutdown, 1})
      end
    else
      _ ->
        Mix.raise("Usage: mix gatehouse.passed.import <gate> <commit> --from <ssh-target>:<path>")
    end
  end
end
