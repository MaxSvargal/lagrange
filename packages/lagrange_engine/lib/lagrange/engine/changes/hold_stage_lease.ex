defmodule Lagrange.Engine.Changes.HoldStageLease do
  @moduledoc """
  `Stage.hold_lease`: writes `holder`'s lease until `expires_at` on the
  stage's run, where the lapsed-stage sweep reads it (`design/FR-430`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine

  @impl true
  def change(changeset, _opts, _context) do
    holder = Ash.Changeset.get_argument(changeset, :holder)
    expires_at = Ash.Changeset.get_argument(changeset, :expires_at)

    Ash.Changeset.after_action(changeset, fn _changeset, stage ->
      with {:ok, run} <- Engine.get_run(stage.run_id, authorize?: false),
           {:ok, _run} <- Engine.hold_stage_lease(run, holder, expires_at, authorize?: false),
           do: {:ok, stage}
    end)
  end
end
