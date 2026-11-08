defmodule Mix.Tasks.Gatehouse.Push do
  use Boundary, classify_to: Gatehouse

  @shortdoc "Pushes HEAD to a remote branch, rebasing and pushing again when it moved"
  @moduledoc """
  Pushes HEAD through `Gatehouse.Push` (`verification/FR-1166`): a push the
  remote rejects because the branch moved is rebased onto it and pushed
  again, the `pre-push` hook gating each attempt, at most three times.

      mix gatehouse.push
      mix gatehouse.push --remote origin --branch main
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args} = OptionParser.parse!(argv, strict: [remote: :string, branch: :string])

    case Gatehouse.Push.run(Gatehouse.Config.root(), opts) do
      {:ok, n} -> Mix.shell().info("push: landed on attempt #{n}")
      {:error, message} -> Mix.raise(message)
    end
  end
end
