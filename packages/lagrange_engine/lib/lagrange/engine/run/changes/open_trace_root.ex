defmodule Lagrange.Engine.Run.Changes.OpenTraceRoot do
  @moduledoc """
  Opens an admitted run's root span, whose trace id is the run id
  (`observability/FR-004`, `Lagrange.Tracing.run_root/1`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, run ->
      :ok = Lagrange.Tracing.run_root(run)
      {:ok, run}
    end)
  end
end
