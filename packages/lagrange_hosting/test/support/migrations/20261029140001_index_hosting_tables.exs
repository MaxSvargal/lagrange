defmodule Lagrange.Hosting.TestSupport.Migrations.IndexHostingTables do
  @moduledoc "The hosting tables' concurrent indexes for the package's suite (`platform/FR-034`)."

  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    create index(:crawler_files, [:tenant_id, :id],
             name: "crawler_files_tenant_id_id_index",
             concurrently: true
           )

    create index(:domain_registrations, [:tenant_id, :id],
             name: "domain_registrations_tenant_id_id_index",
             concurrently: true
           )

    create index(:hosting_application_secrets, [:owner_ref, :id],
             name: "hosting_application_secrets_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_application_setting_changes, [:owner_ref, :id],
             name: "hosting_application_setting_changes_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_application_settings, [:owner_ref, :id],
             name: "hosting_application_settings_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_artifacts, [:owner_ref, :id],
             name: "hosting_artifacts_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_deployments, [:owner_ref, :id],
             name: "hosting_deployments_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_deployments, [:environment_ref, :id],
             name: "hosting_deployments_environment_ref_id_index",
             concurrently: true
           )

    create index(:hosting_environments, [:owner_ref, :id],
             name: "hosting_environments_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_host_requests, [:owner_ref, :id],
             name: "hosting_host_requests_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_installations, [:owner_ref, :id],
             name: "hosting_installations_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_network_grants, [:owner_ref, :id],
             name: "hosting_network_grants_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_next_step_offers, [:owner_ref, :id],
             name: "hosting_next_step_offers_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_operation_records, [:owner_ref, :id],
             name: "hosting_operation_records_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_operation_records, [:sandbox_ref, :occurred_at],
             name: "hosting_operation_records_sandbox_ref_occurred_at_index",
             concurrently: true
           )

    create index(:hosting_payment_connections, [:owner_ref, :id],
             name: "hosting_payment_connections_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_pending_contractions, [:owner_ref, :id],
             name: "hosting_pending_contractions_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_projects, [:owner_ref, :id],
             name: "hosting_projects_owner_ref_id_index",
             concurrently: true
           )

    create index(:hosting_records, [:owner_ref, :id],
             name: "hosting_records_owner_ref_id_index",
             concurrently: true
           )

    create index(:routing_project_labels, [:tenant_id, :id],
             name: "routing_project_labels_tenant_id_id_index",
             concurrently: true
           )
  end

  def down do
    drop_if_exists(
      index(:routing_project_labels, [:tenant_id, :id],
        name: "routing_project_labels_tenant_id_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_records, [:owner_ref, :id], name: "hosting_records_owner_ref_id_index")
    )

    drop_if_exists(
      index(:hosting_projects, [:owner_ref, :id], name: "hosting_projects_owner_ref_id_index")
    )

    drop_if_exists(
      index(:hosting_pending_contractions, [:owner_ref, :id],
        name: "hosting_pending_contractions_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_payment_connections, [:owner_ref, :id],
        name: "hosting_payment_connections_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_operation_records, [:sandbox_ref, :occurred_at],
        name: "hosting_operation_records_sandbox_ref_occurred_at_index"
      )
    )

    drop_if_exists(
      index(:hosting_operation_records, [:owner_ref, :id],
        name: "hosting_operation_records_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_next_step_offers, [:owner_ref, :id],
        name: "hosting_next_step_offers_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_network_grants, [:owner_ref, :id],
        name: "hosting_network_grants_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_installations, [:owner_ref, :id],
        name: "hosting_installations_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_host_requests, [:owner_ref, :id],
        name: "hosting_host_requests_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_environments, [:owner_ref, :id],
        name: "hosting_environments_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_deployments, [:environment_ref, :id],
        name: "hosting_deployments_environment_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_deployments, [:owner_ref, :id],
        name: "hosting_deployments_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_artifacts, [:owner_ref, :id], name: "hosting_artifacts_owner_ref_id_index")
    )

    drop_if_exists(
      index(:hosting_application_settings, [:owner_ref, :id],
        name: "hosting_application_settings_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_application_setting_changes, [:owner_ref, :id],
        name: "hosting_application_setting_changes_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:hosting_application_secrets, [:owner_ref, :id],
        name: "hosting_application_secrets_owner_ref_id_index"
      )
    )

    drop_if_exists(
      index(:domain_registrations, [:tenant_id, :id],
        name: "domain_registrations_tenant_id_id_index"
      )
    )

    drop_if_exists(
      index(:crawler_files, [:tenant_id, :id], name: "crawler_files_tenant_id_id_index")
    )
  end
end
