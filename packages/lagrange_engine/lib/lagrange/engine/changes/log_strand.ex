defmodule Lagrange.Engine.Changes.LogStrand do
  @moduledoc """
  Logs a stranded run with its run, tenant, cause and the state it was taken
  from.

  Without it the only record of a strand is the row itself, and a run a person
  was about to answer ends silently. With it an operator reading the log sees
  each strand as it happens, and can tell a run the sweep was right to end
  from one it was not.

  After the transaction, so a strand that rolls back logs nothing.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Logger

  @impl true
  def change(changeset, _opts, _context) do
    from = changeset.data.state
    last_moved = changeset.data.updated_at

    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, run} ->
        Logger.warning(
          "agents: stranded run #{run.id} tenant #{run.tenant_id} " <>
            "cause #{run.terminal_cause} from #{from}, last moved #{last_moved}",
          run_id: run.id,
          tenant_id: run.tenant_id
        )

        {:ok, run}

      _changeset, error ->
        error
    end)
  end
end
