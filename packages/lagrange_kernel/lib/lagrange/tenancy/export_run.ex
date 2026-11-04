defmodule Lagrange.Tenancy.ExportRun do
  @moduledoc """
  One export of an organization's data (`tenancy/FR-031`, `tenancy/FR-032`):
  who asked or that a purge did, whom it is mailed to, which parts are
  written, and the archive's link and expiry. Outlives the purge, so the
  owner can still download the archive and the purge can read that it
  finished.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Tenancy,
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  @states [:pending, :running, :finished, :failed]

  postgres do
    table("tenant_export_runs")
    repo(&Lagrange.Tenancy.Export.repo/2)

    custom_indexes do
      index([:tenant_id, :inserted_at], name: "tenant_export_runs_tenant_id_inserted_at_index")
    end
  end

  tenant_isolation do
    isolated?(false)
    reason("platform plumbing read by the export and purge workers, never by a tenant")
  end

  tenant_content do
    key(:tenant_id)

    kept(
      "tenancy/FR-031: the export's record outlives the purge; its archive is removed after 7 days"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :trigger, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:requested, :before_purge])
    end

    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:pending)
      constraints(one_of: @states)
    end

    attribute(:requested_by_id, :uuid, public?: true)

    attribute :recipients, {:array, :string} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :done, {:array, :string} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :counts, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute(:manifest, :map, public?: true)
    attribute(:failure, :string, public?: true)
    attribute(:token_hash, :string, sensitive?: true)
    attribute(:link_expires_at, :utc_datetime_usec, public?: true)
    attribute(:expires_at, :utc_datetime_usec, public?: true)
    attribute(:archive_removed_at, :utc_datetime_usec, public?: true)
    attribute(:finished_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  changes do
    change(Lagrange.Tenancy.Changes.SetRowTenant, on: [:create, :update])
  end

  actions do
    read :read do
      primary?(true)
      description("Every export run.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :request do
      description("""
      The owner's request (`tenancy/FR-031`): refused while an export runs, or
      within 24 hours of the last request, naming the export or the next
      allowed time.
      """)

      accept([:tenant_id])
      change(set_attribute(:trigger, :requested))
      validate(Lagrange.Tenancy.Validations.ExportAllowed)
      change(Lagrange.Tenancy.Changes.QueueExport)
    end

    create :before_purge do
      description("The export an offboarding queues before its purge (`tenancy/FR-032`).")
      accept([:tenant_id])
      change(set_attribute(:trigger, :before_purge))
      change(Lagrange.Tenancy.Changes.QueueExport)
    end

    read :in_flight do
      description("The tenant's export that is pending or running, if any.")
      argument(:tenant_id, :uuid, allow_nil?: false)
      filter(expr(tenant_id == ^arg(:tenant_id) and state in [:pending, :running]))
    end

    read :latest do
      description("The tenant's most recent export, of one trigger when given.")
      argument(:tenant_id, :uuid, allow_nil?: false)
      argument(:trigger, :atom, allow_nil?: true)

      filter(
        expr(
          tenant_id == ^arg(:tenant_id) and
            (is_nil(^arg(:trigger)) or trigger == ^arg(:trigger))
        )
      )

      prepare(build(sort: [inserted_at: :desc], limit: 1))
    end

    read :by_token_hash do
      description("The export whose download link carries this token hash.")
      get?(true)
      argument(:token_hash, :string, allow_nil?: false, sensitive?: true)
      filter(expr(token_hash == ^arg(:token_hash)))
    end

    read :expired do
      description("Exports past their expiry whose archive is still stored.")
      filter(expr(not is_nil(expires_at) and expires_at < now() and is_nil(archive_removed_at)))
    end

    update :start do
      description("Marks the export as running.")
      accept([])
      change(set_attribute(:state, :running))
    end

    update :record_part do
      description("Records one exported table and its row count.")
      accept([])
      require_atomic?(false)
      argument(:table, :string, allow_nil?: false)
      argument(:count, :integer, allow_nil?: false)

      change(fn changeset, _context ->
        table = Ash.Changeset.get_argument(changeset, :table)
        count = Ash.Changeset.get_argument(changeset, :count)

        changeset
        |> Ash.Changeset.change_attribute(:done, Enum.uniq(changeset.data.done ++ [table]))
        |> Ash.Changeset.change_attribute(:counts, Map.put(changeset.data.counts, table, count))
      end)
    end

    update :finish do
      description("Marks the export finished, with its manifest and download link.")
      accept([:manifest, :token_hash, :link_expires_at, :expires_at])
      change(set_attribute(:state, :finished))
      change(set_attribute(:finished_at, &DateTime.utc_now/0))
    end

    update :fail do
      description("Marks the export failed, with the failure.")
      accept([:failure])
      change(set_attribute(:state, :failed))
      change(set_attribute(:finished_at, &DateTime.utc_now/0))
    end

    update :remove_archive do
      description("Records that the export's archive was removed from storage.")
      accept([])
      change(set_attribute(:archive_removed_at, &DateTime.utc_now/0))
    end
  end
end
