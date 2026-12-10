defmodule Mix.Tasks.Gatehouse.Githooks do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Points git's hooks at the ones gatehouse ships"
  @moduledoc """
  Sets `core.hooksPath` to `Gatehouse.Githooks.dir/0`, whose `pre-push` runs
  `mix gatehouse.passed precommit <sha>` for each head pushed to `main`, which
  needs the green `mix precommit` recorded on it (`testing/FR-1190`), and
  `mix openspec.check` otherwise. A
  repository that keeps hooks of its own (a `core.hooksPath` outside any
  gatehouse) is left as it is, and so is a directory that is no git checkout.
  `--check` installs nothing and fails when `core.hooksPath` leaves this checkout
  (`testing/FR-925`). Setting the hooks also warns about a `precommit` or
  `prepush` alias in `mix.exs` that records no pass, and still succeeds
  (`testing/FR-1228`).

      mix gatehouse.githooks
      mix gatehouse.githooks --check
      mix gatehouse.githooks --only commit-msg

  `--only commit-msg` installs `commit_msg_dir/0`, the `commit-msg` hook alone, for a clone that
  commits but never pushes (`verification/FR-1425`).
  """
  use Mix.Task

  @impl Mix.Task
  def run(["--check"]) do
    case Gatehouse.Githooks.check(Gatehouse.Config.root()) do
      :ok -> Mix.shell().info("git core.hooksPath: inside this checkout, or unset")
      {:error, finding} -> Mix.raise(finding)
    end
  end

  def run(args) do
    root = Gatehouse.Config.root()
    hooks = hooks_dir(args)

    case Gatehouse.Githooks.install(root, hooks) do
      :ok -> Mix.shell().info("git core.hooksPath -> #{hooks}")
      {:kept, path} -> Mix.shell().info("git core.hooksPath stays #{path}")
      :no_checkout -> :ok
    end

    only? = hooks != Gatehouse.Githooks.dir()

    if only?, do: :ok, else: warn_aliases(root)

    :ok
  end

  defp hooks_dir(args) do
    case OptionParser.parse(args, strict: [only: :string]) do
      {[], [], []} -> Gatehouse.Githooks.dir()
      {[only: "commit-msg"], [], []} -> Gatehouse.Githooks.commit_msg_dir()
      _ -> Mix.raise("usage: mix gatehouse.githooks [--check | --only commit-msg]")
    end
  end

  defp warn_aliases(root) do
    [:precommit, :prepush]
    |> Enum.map(&Gatehouse.AliasFinding.finding(&1, root))
    |> Enum.reject(&is_nil/1)
    |> Enum.each(&Mix.shell().error("warning: " <> &1))
  end
end
