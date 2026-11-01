defmodule Mix.Tasks.Gatehouse.MergeDriver do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Registers the bookkeeping merge driver in this clone"
  @moduledoc """
  Registers git's `bookkeeping` merge driver in this clone's config, which git
  never takes from a repository, so `mix setup` runs it. Outside a checkout it
  does nothing.
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    case Gatehouse.Githooks.merge_driver(File.cwd!()) do
      :no_checkout -> Mix.shell().info("not a git checkout; no merge driver registered")
      driver -> Mix.shell().info("git merge.bookkeeping -> #{driver}")
    end
  end
end
