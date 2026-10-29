defmodule LagrangeAdminWeb.Pages do
  @moduledoc """
  Every page the sidebar lists and every LiveResource the router mounts,
  declared once (`admin-console/FR-058`): the platform's here, the
  product's in its `LagrangeAdminWeb.ProductAdmin` declaration, read at run
  time (`admin-console/FR-059`). A LiveResource is named under
  `LagrangeAdminWeb`, as the router's scope names it, so this module holds no
  reference to the pages it lists.
  """
  @moduledoc tier: :internal

  alias LagrangeAdminWeb.ProductAdmin

  @type page :: %{
          required(:path) => String.t(),
          required(:label) => String.t(),
          required(:icon) => String.t(),
          required(:group) => atom() | nil,
          optional(:live_resource) => module(),
          optional(:only) => [atom()],
          optional(:nav?) => boolean()
        }

  @groups [
    customers: "Customers",
    agents: "Agents",
    catalog: "Catalog",
    billing: "Billing",
    platform: "Platform"
  ]

  @pages [
    %{path: "/", label: "Home", icon: "hero-home", group: nil},
    %{
      path: "/tenants",
      label: "Tenants",
      icon: "hero-building-office-2",
      group: :customers,
      live_resource: TenantLive,
      only: [:index]
    },
    %{
      path: "/users",
      label: "Users",
      icon: "hero-users",
      group: :customers,
      live_resource: UserLive,
      only: [:index, :show]
    },
    %{
      path: "/threads",
      label: "Threads",
      icon: "hero-chat-bubble-left-right",
      group: :agents,
      live_resource: ThreadLive,
      only: [:index]
    },
    %{
      path: "/client-errors",
      label: "Browser errors",
      icon: "hero-bug-ant",
      group: :agents,
      live_resource: ClientErrorLive,
      only: [:index, :show]
    },
    %{path: "/performance", label: "Performance", icon: "hero-chart-bar", group: :agents},
    %{path: "/observability", label: "Observability", icon: "hero-signal", group: :agents},
    %{path: "/agents", label: "Agent matrix", icon: "hero-table-cells", group: :agents},
    %{path: "/agents/prompts", label: "Prompts", icon: "hero-document-text", group: :agents},
    %{path: "/agents/tiers", label: "Model tiers", icon: "hero-cpu-chip", group: :agents},
    %{path: "/agents/images", label: "Image models", icon: "hero-photo", group: :agents},
    %{path: "/agents/caps", label: "Plan caps", icon: "hero-scale", group: :agents},
    %{path: "/agents/experiments", label: "Experiments", icon: "hero-beaker", group: :agents},
    %{
      path: "/agents/replays",
      label: "Replays",
      icon: "hero-arrow-path-rounded-square",
      group: :agents
    },
    %{path: "/agents/map", label: "System map", icon: "hero-map", group: :agents},
    %{
      path: "/billing/subscriptions",
      label: "Subscriptions",
      icon: "hero-credit-card",
      group: :billing,
      live_resource: SubscriptionLive,
      only: [:index, :show]
    },
    %{
      path: "/billing/events",
      label: "Provider events",
      icon: "hero-inbox-arrow-down",
      group: :billing,
      live_resource: ProviderEventLive,
      only: [:index, :show]
    },
    %{
      path: "/billing/plans",
      label: "Plans",
      icon: "hero-rectangle-stack",
      group: :billing,
      live_resource: PlanLive,
      only: [:index, :show]
    },
    %{
      path: "/billing/credit-packs",
      label: "Credit packs",
      icon: "hero-squares-plus",
      group: :billing,
      live_resource: CreditPackLive,
      only: [:index, :show]
    },
    %{
      path: "/billing/credit-grants",
      label: "Credit grants",
      icon: "hero-ticket",
      group: :billing,
      live_resource: CreditGrantLive,
      only: [:index, :show]
    },
    %{
      path: "/operators",
      label: "Operators",
      icon: "hero-shield-check",
      group: :platform,
      live_resource: OperatorLive,
      only: [:index, :show]
    },
    %{
      path: "/operators/permissions",
      label: "Operator permissions",
      icon: "hero-key",
      group: :platform
    },
    %{
      path: "/audit",
      label: "Audit log",
      icon: "hero-clipboard-document-list",
      group: :platform,
      live_resource: AuditLive,
      only: [:index, :show]
    },
    %{
      path: "/effects",
      label: "Effect runs",
      icon: "hero-paper-airplane",
      group: :platform,
      live_resource: EffectRunLive,
      only: [:index, :show]
    },
    %{
      path: "/webhooks/deliveries",
      label: "Webhook deliveries",
      icon: "hero-signal",
      group: :platform,
      live_resource: WebhookDeliveryLive,
      only: [:index, :show]
    }
  ]

  @test_screens if Application.compile_env(:lagrange_admin_kit, :test_screens, false),
                  do: [
                    %{
                      path: "/test/guarded",
                      label: "Guarded",
                      icon: "hero-beaker",
                      group: nil,
                      live_resource: TestSupport.GuardedLive,
                      only: [:index, :show],
                      nav?: false
                    }
                  ],
                  else: []

  @doc "The sidebar groups, in order, with their labels."
  @spec groups() :: [{atom(), String.t()}]
  def groups, do: @groups

  @doc "Every declared page, the platform's then the product's."
  @spec all() :: [page()]
  def all, do: platform() ++ product() ++ @test_screens

  @doc "The platform's own pages."
  @spec platform() :: [page()]
  def platform, do: @pages

  @doc "The pages the configured `LagrangeAdminWeb.ProductAdmin` declares."
  @spec product() :: [page()]
  def product, do: product(ProductAdmin.Info.configured())

  defp product(nil), do: []

  defp product(module) do
    key = {__MODULE__, module, module.module_info(:md5)}

    case :persistent_term.get(key, nil) do
      nil ->
        pages = Enum.map(ProductAdmin.Info.pages(module), &ProductAdmin.Info.page/1)
        :persistent_term.put(key, pages)
        pages

      pages ->
        pages
    end
  end

  @doc "The pages the router mounts as LiveResources."
  @spec live_resources() :: [page()]
  def live_resources, do: Enum.filter(all(), &Map.has_key?(&1, :live_resource))

  @doc "The platform's pages the router mounts as LiveResources."
  @spec platform_live_resources() :: [page()]
  def platform_live_resources, do: Enum.filter(platform(), &Map.has_key?(&1, :live_resource))

  @doc "The full name of every declared LiveResource."
  @spec live_resource_modules() :: [module()]
  def live_resource_modules do
    product = ProductAdmin.Info.configured()
    root = product && product |> Module.split() |> hd() |> List.wrap() |> Module.concat()

    for(
      page <- platform_live_resources(),
      do: Module.concat(LagrangeAdminWeb, page.live_resource)
    ) ++
      for(page <- product(), Map.has_key?(page, :live_resource), do: page.live_resource) ++
      if(root,
        do: for(page <- @test_screens, do: Module.concat(root, page.live_resource)),
        else: []
      )
  end

  @doc "The sidebar: the ungrouped entries, then each group with its entries."
  @spec nav() :: %{top: [page()], sections: [{atom(), String.t(), [page()]}]}
  def nav do
    pages = Enum.filter(all(), &Map.get(&1, :nav?, true))

    %{
      top: Enum.filter(pages, &is_nil(&1.group)),
      sections:
        for {group, label} <- @groups do
          {group, label, Enum.filter(pages, &(&1.group == group))}
        end
    }
  end
end
