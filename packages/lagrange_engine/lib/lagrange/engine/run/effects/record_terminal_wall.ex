defmodule Lagrange.Engine.Run.Effects.RecordTerminalWall do
  @moduledoc """
  The `:record_terminal_wall` effect (`platform/FR-021`, `agents/FR-291`):
  records the wall a run's ending is, mapped from its terminal cause.

  | Terminal cause | Wall |
  |---|---|
  | `:verification_exhausted` | `verification_exhausted` |
  | `:continuations_exhausted` | `continuations_exhausted` |
  | `:timeout`, `:stage_ceiling` | `stage_timed_out` |
  | `:cancelled_by_user` | `stopped_by_person` |
  | `:gate_expired` | `decision_expired` |

  Every other cause, `:ok` included, records nothing. The wall is the run's,
  not a stage's: the run row names the role it ended in, which goes in the
  facts, but not the stage row.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Walls

  @codes %{
    verification_exhausted: :verification_exhausted,
    continuations_exhausted: :continuations_exhausted,
    timeout: :stage_timed_out,
    stage_ceiling: :stage_timed_out,
    cancelled_by_user: :stopped_by_person,
    gate_expired: :decision_expired
  }

  @doc "The wall code a terminal cause maps to, or `nil`."
  @spec code(atom() | nil) :: atom() | nil
  def code(cause), do: Map.get(@codes, cause)

  @doc "Whether `run`'s ending is a wall."
  @spec wall?(Run.t()) :: boolean()
  def wall?(%Run{terminal_cause: cause}), do: code(cause) != nil

  @doc "The wall `run`'s ending is, with the `detail` the ending's action carried."
  @spec payload(Run.t(), Ash.Changeset.t() | nil) :: map()
  def payload(%Run{} = run, changeset) do
    detail =
      case changeset && Ash.Changeset.get_argument(changeset, :detail) do
        detail when is_map(detail) -> detail
        _none -> %{}
      end

    %{
      "run_id" => run.id,
      "code" => to_string(code(run.terminal_cause)),
      "detail" =>
        Map.merge(detail, %{
          "terminal_cause" => to_string(run.terminal_cause),
          "failed_stage" => run.failed_stage && to_string(run.failed_stage)
        })
    }
  end

  @impl true
  def run(%{"run_id" => run_id, "code" => code, "detail" => detail}, _context) do
    Walls.record(%{run_id: run_id, code: String.to_existing_atom(code), detail: detail})
  end
end
