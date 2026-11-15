defmodule Mix.Tasks.Gatehouse.Passed.Import do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Records a gate pass proven in another checkout, so a push of it is accepted"
  @moduledoc """
  Copies the `gate` pass recorded for `commit` in a remote checkout's
  `_build/<gate>.passed` into this checkout's record, when the remote tree
  equals this commit's tree and this tree is clean at it (`testing/FR-1111`).
  The row carries a fourth column, `from:<ssh-target>`.

  With `--patch FILE`, the records patch the host prepush wrote beside its
  exit file (`coding-loop/FR-389`), the pass is of the commit with the patch
  applied: the patch is checked to touch only rehearsal records, baselines
  and ceilings, committed alone on the commit with a `Records-For:` trailer,
  and the pass is recorded for that new commit.

      mix gatehouse.passed.import prepush <commit> --from <ssh-target>:<checkout-path>
      mix gatehouse.passed.import prepush <commit> --from <ssh-target>:<checkout-path> --patch <file>
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [from: :string, patch: :string])

    with [gate, commit] <- args,
         spec when is_binary(spec) <- opts[:from],
         {:ok, remote} <- Gatehouse.PassImport.parse_remote(spec) do
      case Gatehouse.PassImport.import_pass(gate, commit, remote, Gatehouse.Config.root(),
             patch: opts[:patch]
           ) do
        {:ok, message} ->
          Mix.shell().info(message)

        {:error, message} ->
          Mix.shell().error(message)
          exit({:shutdown, 1})
      end
    else
      _ ->
        Mix.raise(
          "Usage: mix gatehouse.passed.import <gate> <commit> --from <ssh-target>:<path> [--patch <file>]"
        )
    end
  end
end
