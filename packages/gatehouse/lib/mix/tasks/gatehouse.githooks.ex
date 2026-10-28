defmodule Mix.Tasks.Gatehouse.Githooks do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Points git's hooks at the ones gatehouse ships"
  @moduledoc """
  Sets `core.hooksPath` to `Gatehouse.Githooks.dir/0`, whose `pre-push` runs
  `mix prepush` for a push to `main` and `mix openspec.check` otherwise. A
  repository that keeps hooks of its own (a `core.hooksPath` outside any
  gatehouse) is left as it is, and so is a directory that is no git checkout.

      mix gatehouse.githooks
  """
  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    case Gatehouse.Githooks.install(Gatehouse.Config.root()) do
      :ok -> Mix.shell().info("git core.hooksPath -> #{Gatehouse.Githooks.dir()}")
      {:kept, path} -> Mix.shell().info("git core.hooksPath stays #{path}")
      :no_checkout -> :ok
    end
  end
end
