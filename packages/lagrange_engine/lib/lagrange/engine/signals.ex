defmodule Lagrange.Engine.Signals do
  @moduledoc """
  The signals a run emits in the transaction that ends it
  (`engine/FR-559`): `run_completed`, `run_failed`, `run_cancelled` and
  `run_expired`. Each names the run, its pipeline, the step it ended on,
  the record it was admitted for (`engine/FR-557`) where there is one, the
  outcome (the run's terminal cause) and the tenant. A product listens with
  `signals_in`; a listener delivered by `AshOban.Signals` runs after the
  commit, under the run's tenant.
  """
  @moduledoc tier: :extension
  use Ash.Signals

  signals do
    signal :run_completed do
      argument(:run_id, :uuid, allow_nil?: false)
      argument(:pipeline, :string, allow_nil?: false)
      argument(:step, :string)
      argument(:subject_resource, :string)
      argument(:subject_id, :string)
      argument(:outcome, :string, allow_nil?: false)
      argument(:tenant_id, :uuid, allow_nil?: false)
    end

    signal :run_failed do
      argument(:run_id, :uuid, allow_nil?: false)
      argument(:pipeline, :string, allow_nil?: false)
      argument(:step, :string)
      argument(:subject_resource, :string)
      argument(:subject_id, :string)
      argument(:outcome, :string, allow_nil?: false)
      argument(:tenant_id, :uuid, allow_nil?: false)
    end

    signal :run_cancelled do
      argument(:run_id, :uuid, allow_nil?: false)
      argument(:pipeline, :string, allow_nil?: false)
      argument(:step, :string)
      argument(:subject_resource, :string)
      argument(:subject_id, :string)
      argument(:outcome, :string, allow_nil?: false)
      argument(:tenant_id, :uuid, allow_nil?: false)
    end

    signal :run_expired do
      argument(:run_id, :uuid, allow_nil?: false)
      argument(:pipeline, :string, allow_nil?: false)
      argument(:step, :string)
      argument(:subject_resource, :string)
      argument(:subject_id, :string)
      argument(:outcome, :string, allow_nil?: false)
      argument(:tenant_id, :uuid, allow_nil?: false)
    end
  end
end
