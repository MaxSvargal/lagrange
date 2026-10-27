defmodule LagrangeAdminWeb.ClientErrorLive do
  @moduledoc """
  `/client-errors`: the browser errors the platform recorded, most recently
  seen first, filterable by tenant and source. A row links to its run, when
  it has one. Read-only: errors are telemetry, purged thirty days after they
  were last seen.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.ClientErrorLive.Filters
  alias LagrangeAdminWeb.Filters.OneOf
  alias LagrangeAdminWeb.Links

  backpex do
    resource Lagrange.Engine.ClientError
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    singular_name "Browser error"
    plural_name "Browser errors"
    init_order %{by: :last_seen_at, direction: :desc}

    fields do
      field :last_seen_at do
        label "Last seen"
      end

      field :source do
        module Backpex.Fields.Text
      end

      field :message do
        module Backpex.Fields.Text
        searchable(true)
      end

      field :count do
        module Backpex.Fields.Number
        label "Reports"
      end

      field :dropped_count do
        module Backpex.Fields.Number
        label "Dropped"
      end

      field :page_url do
        module Backpex.Fields.Text
        label "Page"
      end

      field :run_id do
        module Backpex.Fields.Text
        label "Run"
        render(&Links.run/1)
      end

      field :tenant_id do
        module Backpex.Fields.Text
        label "Tenant"
        render(&LagrangeAdminWeb.Links.tenant/1)
      end

      field :stack do
        module Backpex.Fields.Textarea
        only([:show])
      end

      field :truncated? do
        module Backpex.Fields.Boolean
        label "Truncated"
        only([:show])
      end

      field :user_agent do
        module Backpex.Fields.Text
        only([:show])
      end

      field :first_seen_at do
        label "First seen"
        only([:show])
      end
    end

    filters do
      filter :tenant_id do
        module Filters.Tenant
      end

      filter :source do
        module OneOf
      end
    end
  end
end
