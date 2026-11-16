defmodule Mix.Tasks.Gatehouse.Githooks do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Points git's hooks at the ones gatehouse ships"
  @moduledoc """
  Sets `core.hooksPath` to `Gatehouse.Githooks.dir/0`, whose `pre-push` runs
  `mix gatehouse.passed prepush <sha>` for each head pushed to `main`, which
  needs the pass `mix prepush` recorded on it (`testing/FR-940`), and
  `mix openspec.check` otherwise. A
  repository that keeps hooks of its own (a `core.hooksPath` outside any
  gatehouse) is left as it is, and so is a directory that is no git checkout.
  `--check` installs nothing and fails when `core.hooksPath` leaves this checkout
  (`testing/FR-925`). Setting the hooks also warns about a `precommit` or
  `prepush` alias in `mix.exs` that records no pass, and still succeeds
  (`testing/FR-1228`).

      mix gatehouse.githooks
      mix gatehouse.githooks --check
  """
  use Mix.Task

  @impl Mix.Task
  def run(["--check"]) do
    case Gatehouse.Githooks.check(Gatehouse.Config.root()) do
      :ok -> Mix.shell().info("git core.hooksPath: inside this checkout, or unset")
      {:error, finding} -> Mix.raise(finding)
    end
  end

  def run(_args) do
    root = Gatehouse.Config.root()

    case Gatehouse.Githooks.install(root) do
      :ok -> Mix.shell().info("git core.hooksPath -> #{Gatehouse.Githooks.dir()}")
      {:kept, path} -> Mix.shell().info("git core.hooksPath stays #{path}")
      :no_checkout -> :ok
    end

    [:precommit, :prepush]
    |> Enum.map(&Gatehouse.AliasFinding.finding(&1, root))
    |> Enum.reject(&is_nil/1)
    |> Enum.each(&Mix.shell().error("warning: " <> &1))

    :ok
  end
end
