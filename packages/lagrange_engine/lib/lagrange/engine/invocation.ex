defmodule Lagrange.Engine.Invocation do
  @moduledoc """
  One dispatched executor call and its own share of the stage's account
  (`engine/FR-438`), written by `Lagrange.Engine.Changes.RecordInvocation` in the
  stage's `:record_account` transaction. Never updated.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Run

  postgres do
    table("engine_invocations")

    references do
      reference(:run, on_delete: :delete)
      reference(:stage, on_delete: :delete)
    end

    custom_indexes do
      index([:stage_id], name: "engine_invocations_stage_id_index", concurrently: true)

      index([:run_id, :session_ref],
        name: "engine_invocations_run_id_session_ref_index",
        concurrently: true
      )

      index([:tenant_id, :id], name: "engine_invocations_tenant_id_id_index", concurrently: true)
    end
  end

  policies do
    # The platform-admin bypass is prepended by `Lagrange.Resource.OperatorAccess`.
    policy action_type(:read) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent,
         parent: Lagrange.Engine.Run, attribute: :run_id, two_sided?: false}
      )
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    from(:run)
    removed_with(:run)
  end

  attributes do
    attribute :tenant_id, :uuid do
      writable?(false)
      allow_nil?(false)
    end

    uuid_v7_primary_key(:id)

    attribute(:executor_id, :string, allow_nil?: false, public?: true)
    attribute(:version, :string, allow_nil?: false, public?: true)
    attribute(:operation, :string, allow_nil?: false, public?: true)
    attribute(:request_key, :string, allow_nil?: false, public?: true)
    attribute(:recording_id, :uuid, public?: true)
    attribute(:session_ref, :string, public?: true)

    attribute :origin, :atom do
      allow_nil?(false)
      default(:live)
      public?(true)
      constraints(one_of: [:live, :replayed, :backfill])
    end

    attribute :outcome, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:ok, :failed])
    end

    attribute(:reported?, :boolean, allow_nil?: false, public?: true)
    attribute(:input_tokens, :integer, public?: true)
    attribute(:output_tokens, :integer, public?: true)
    attribute(:cache_read_tokens, :integer, public?: true)
    attribute(:cache_write_tokens, :integer, public?: true)
    attribute(:turns, :integer, public?: true)
    attribute(:tool_calls, :integer, public?: true)
    attribute(:duration_ms, :integer, public?: true)
    attribute(:cost_usd, :decimal, public?: true)
    attribute(:started_at, :utc_datetime_usec, allow_nil?: false, public?: true)

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :stage, Lagrange.Engine.Stage do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
      attribute_type(:uuid)
    end
  end

  actions do
    read :read do
      description("Every invocation the caller's tenant can see.")
      primary?(true)
    end

    read :for_run do
      description("Every executor call of one run, oldest first (`engine/FR-419`).")
      argument(:run_id, :uuid, allow_nil?: false)
      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [started_at: :asc, id: :asc]))
    end

    read :unrecorded_for_run do
      description("""
      The calls of one `:record` run that kept no recording (`agents/FR-420/S2`).
      """)

      argument(:run_id, :uuid, allow_nil?: false)

      filter(
        expr(run_id == ^arg(:run_id) and is_nil(recording_id) and run.executor_mode == :record)
      )

      prepare(build(sort: [started_at: :asc, id: :asc]))
    end

    create :record do
      description("Records one dispatched call's share of its stage's account.")

      accept([
        :run_id,
        :stage_id,
        :executor_id,
        :version,
        :operation,
        :request_key,
        :recording_id,
        :session_ref,
        :origin,
        :outcome,
        :reported?,
        :input_tokens,
        :output_tokens,
        :cache_read_tokens,
        :cache_write_tokens,
        :turns,
        :tool_calls,
        :duration_ms,
        :cost_usd,
        :started_at
      ])
    end
  end
end
