defmodule Lagrange.ModelAccess.MediaJob do
  @moduledoc """
  One media request sent to a provider (`model-access/FR-047`): its estimate,
  the provider's reference and, once the job ends, its cost and asset.

  `:complete` and `:fail` change only a job still `:submitted` or `:running`,
  in one statement, so a second webhook or a poll that races one is refused
  and changes nothing.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.ModelAccess,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    extensions: [AshOban, Lagrange.Resource, Lagrange.Resource.OperatorAccess],
    authorizers: [Ash.Policy.Authorizer]

  @modalities [:image, :video, :speech, :avatar, :transcription]
  @open [:submitted, :running]

  postgres do
    table("media_jobs")

    custom_indexes do
      index([:tenant_id, :id], name: "media_jobs_tenant_id_id_index", concurrently: true)
      index([:provider, :job_ref], all_tenants?: true)
      index([:poll_at], where: "status IN ('submitted', 'running')", all_tenants?: true)
    end
  end

  oban do
    scheduled_actions do
      schedule :poll, "* * * * *" do
        action(:poll_overdue)
        queue(:trigger_convergence)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.ModelAccess.MediaJob.AshOban.ActionWorker.Poll)
      end
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  policies do
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(always())
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :modality, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: @modalities)
    end

    attribute :operation, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :provider, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute(:job_ref, :string, public?: true, constraints: [trim?: false])

    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      default(:submitted)
      constraints(one_of: [:submitted, :running, :succeeded, :failed, :cancelled])
    end

    attribute :estimate, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute(:cost, :integer, public?: true, constraints: [min: 0])
    attribute(:run_id, :uuid, public?: true)
    attribute(:stage, :string, public?: true)
    attribute(:project_id, :uuid, public?: true)
    attribute(:reason, :string, public?: true)
    attribute(:asset_id, :uuid, public?: true)
    attribute(:poll_at, :utc_datetime_usec, public?: true)

    timestamps()
  end

  actions do
    read :read do
      description("The tenant's media jobs.")
      primary?(true)
    end

    read :by_ref do
      description("The job `provider` knows as `job_ref`, in any tenant: a webhook names none.")
      get?(true)
      multitenancy(:bypass)

      argument(:provider, :string, allow_nil?: false)
      argument(:job_ref, :string, allow_nil?: false, constraints: [trim?: false])

      filter(expr(provider == ^arg(:provider) and job_ref == ^arg(:job_ref)))
    end

    read :overdue do
      description("Open jobs past their poll time, in any tenant.")
      multitenancy(:bypass)
      filter(expr(status in ^@open and poll_at < now()))
      prepare(build(sort: [poll_at: :asc], limit: 200))
    end

    action :poll_overdue do
      description(
        "Asks each overdue job's provider for its status; the `:poll` schedule calls it."
      )

      run(fn _input, _context -> Lagrange.ModelAccess.Media.poll_overdue() end)
    end

    create :submit do
      description("Records a job the provider accepted, with its reservation's estimate.")

      accept([
        :modality,
        :operation,
        :provider,
        :job_ref,
        :estimate,
        :run_id,
        :stage,
        :project_id,
        :poll_at
      ])
    end

    update :complete do
      description("An open job ends with its result stored as `asset_id` and its cost.")
      accept([:cost, :asset_id])
      validate(attribute_in(:status, @open))
      change(set_attribute(:status, :succeeded))
    end

    update :fail do
      description("An open job ends failed, or cancelled when `reason` is \"cancelled\".")
      accept([:cost])
      argument(:reason, :string, allow_nil?: false)
      validate(attribute_in(:status, @open))
      change(set_attribute(:reason, arg(:reason)))

      change(
        atomic_update(
          :status,
          expr(if ^arg(:reason) == "cancelled", do: :cancelled, else: :failed)
        )
      )
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
