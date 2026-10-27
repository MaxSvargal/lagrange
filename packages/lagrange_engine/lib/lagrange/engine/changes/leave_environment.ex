defmodule Lagrange.Engine.Changes.LeaveEnvironment do
  @moduledoc """
  Detaches an ending run from its environment in the transaction that ends
  it (`engine/FR-435`). A cancelled, rerouted or stranded run leaves its
  sandbox to hosting's release sweep; a run that ends otherwise keeps it for
  the person to look at. A failed detach is logged and never fails the end.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.HoldEnvironment
  alias Lagrange.Engine.Changes.Release
  alias Lagrange.Engine.Workspace

  @releasing [:cancel, :reroute, :strand]

  @impl true
  def change(changeset, _opts, _context) do
    release? = changeset.action.name in @releasing

    Release.after_write(changeset, &detach(&1, release?),
      describe: &"run #{&1.id} ended still attached to its environment"
    )
  end

  @impl true
  def atomic(changeset, opts, _context) do
    Lagrange.Engine.Changes.TerminalTail.atomic(
      changeset,
      opts,
      "detaching writes hosting's attachment in the ending's transaction -- see this module"
    )
  end

  defp detach(run, release?) do
    case Workspace.detach_holder(
           run.id,
           [release?: release?, at: run.terminated_at] ++ HoldEnvironment.holder_opts(run)
         ) do
      {:ok, _attachment} -> :ok
      {:error, error} -> {:error, error}
    end
  end
end
