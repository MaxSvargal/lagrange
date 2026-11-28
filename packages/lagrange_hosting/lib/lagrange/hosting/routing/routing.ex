defmodule Lagrange.Hosting.Routing do
  @moduledoc """
  Hostname → environment routing and certificate authorization.

  `DomainRegistration` is read before any tenant context exists: the hostname
  determines the tenant. It is bounded to `hostname → {tenant_id, environment_id,
  tenant_state}`, lives in the public schema, and only the `ask` endpoint and the
  host-resolution plug call it.

  Caddy owns certificate issuance, storage, renewal, and OCSP; the platform models
  only what it decides and observes, `AuthorizationRecord`.
  """
  @moduledoc tier: :public
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Lagrange.Hosting.Routing.DomainRegistration do
      define(:get_domain, action: :read, get_by: [:id])
      define(:list_all_domains, action: :read)
      define(:list_domains, action: :for_environment, args: [:environment_id])

      define(:list_domains_for_environments,
        action: :for_environments,
        args: [:environment_ids]
      )
    end

    resource Lagrange.Hosting.Routing.ProjectLabel do
      define(:claim_project_label, action: :claim)
      define(:project_label, action: :for_project, args: [:project_id])
      define(:project_label_by_label, action: :by_label, args: [:label])
      define(:release_project_label, action: :release)
    end

    resource Lagrange.Hosting.Routing.CrawlerFile do
      define(:crawler_file,
        action: :for_environment,
        args: [:environment_id],
        not_found_error?: false
      )

      define(:crawler_files_for_edge, action: :for_edge, args: [:environment_ids])
      define(:put_crawler_file, action: :put)
      define(:clear_crawler_file, action: :clear)
    end

    resource Lagrange.Hosting.Routing.PageSnapshot do
      define(:page_snapshot,
        action: :page,
        args: [:environment_id, :path],
        not_found_error?: false
      )

      define(:page_snapshots, action: :for_environment, args: [:environment_id])
    end

    resource Lagrange.Hosting.Routing.AuthorizationRecord do
      define(:list_authorization_records, action: :read)
      define(:record_authorization, action: :record)
      define(:expired_authorization_records, action: :expired, args: [:cutoff])
    end

    resource(Lagrange.Hosting.Routing.IssuedHostname)
  end

  defdelegate authorize_hostname(hostname), to: Lagrange.Hosting.Routing.Authorize
  defdelegate attach_domain(params, opts \\ []), to: Lagrange.Hosting.Routing.Manage
  defdelegate detach_domain(registration, opts \\ []), to: Lagrange.Hosting.Routing.Manage
  defdelegate lookup_hostname(hostname), to: Lagrange.Hosting.Routing.Manage
  defdelegate frame_hostname(tenant_id, opts \\ []), to: Lagrange.Hosting.Routing.Derive

  defdelegate tenant_id_from_frame_hostname(hostname, opts \\ []),
    to: Lagrange.Hosting.Routing.Derive

  defdelegate release_environment_domains(environment_id, opts \\ []),
    to: Lagrange.Hosting.Routing.Release
end
