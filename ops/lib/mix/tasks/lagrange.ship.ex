defmodule Mix.Tasks.Lagrange.Ship do
  @shortdoc "Lands branches, pushes the green land tree to origin main and confirms it"
  @moduledoc """
  Ships BRANCH... through `Ops.Ship` (`coding-loop/FR-256`): `mix
  lagrange.land` with the same arguments, then, only on its green result,
  a fetch, the check that `origin/main` is an ancestor of the land tree's
  head, the atomic leased push of `HEAD` to `main` and `green` with ssh
  keepalives and the `ls-remote`
  check that origin's `main` is that head. With `--log`, it appends one
  decisions row with the undo command. Any failing step stops it with its
  fix before the push.

      mix lagrange.ship BRANCH... [--name NAME] [--log PATH]
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, branches} = OptionParser.parse!(argv, strict: [name: :string, log: :string])

    if branches == [],
      do: Mix.raise("usage: mix lagrange.ship BRANCH... [--name NAME] [--log PATH]")

    case Ops.Ship.run(Ops.Gates.root(), branches, opts) do
      {:ok, head} -> Mix.shell().info("lagrange.ship: pushed #{head} to origin main")
      {:error, message} -> Mix.raise("lagrange.ship: " <> message)
    end
  end
end
