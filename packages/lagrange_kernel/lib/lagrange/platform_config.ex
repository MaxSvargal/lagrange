defmodule Lagrange.Platform.Config do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The platform's processes and repo as the host names them (`platform/FR-009`):
  `config :lagrange_kernel, Lagrange.Platform` holds `pubsub:`, `task_supervisor:`,
  `oban:`, `root_extras:` and `max_heap_mb:`; the repo is `config :lagrange_kernel, :repo`.
  The installed packages list their extensions under `lagrange_extensions` (`platform/FR-072`).
  """

  @app :lagrange_kernel

  @moved [
    :product,
    :ash_domains,
    :identity_base_url,
    :identity_from,
    :admin_base_url,
    :token_signing_secret,
    :confirmation_link_on_screen,
    :local_identity_email,
    :operator_password_auth?,
    :spend_bound_consulters,
    :tenant_content_domains,
    :dev_compose,
    :row_level_security,
    Lagrange.Platform,
    Lagrange.Platform.Drain,
    Lagrange.Mailer,
    Lagrange.Mailer.UnisenderGo.Credential,
    Lagrange.Tenancy.Tenant,
    Lagrange.Tenancy.Lifecycle,
    Lagrange.Tenancy.Export,
    Lagrange.Webhooks,
    Lagrange.Webhooks.Inbound,
    Lagrange.Metering.Bounds,
    Lagrange.Metering.PeriodSums,
    Lagrange.Metering.Changes.DeidentifyTenantRecords,
    Lagrange.Outbox,
    Lagrange.Accounts.ApiIdempotencyKey,
    Lagrange.Accounts.Notification.Telegram,
    Lagrange.Http.Destination,
    Lagrange.Verification.Resolver
  ]

  @doc "Every key under `config :lagrange_kernel, Lagrange.Platform`."
  @spec all() :: keyword()
  def all, do: Lagrange.Config.get_env(:lagrange_kernel, Lagrange.Platform, [])

  @doc "Every key `app` configures."
  @spec all_env(atom()) :: keyword()
  def all_env(app), do: Application.get_all_env(app)

  @doc "The repo every platform resource and query writes through."
  @spec repo() :: module()
  defdelegate repo, to: Lagrange.Resource

  @doc "The PubSub the platform broadcasts on."
  @spec pubsub() :: atom()
  def pubsub, do: Keyword.get(all(), :pubsub, Lagrange.Platform.PubSub)

  @doc "The task supervisor the platform starts its unlinked work under."
  @spec task_supervisor() :: atom()
  def task_supervisor, do: Keyword.get(all(), :task_supervisor, Lagrange.Platform.TaskSupervisor)

  @doc "The name a person reads for the product: in its pages, mail, passkeys and commit trailers."
  @spec product_name() :: String.t()
  defdelegate product_name, to: Lagrange.Config

  @doc "The `{module, function}` component the root layout renders first in `<body>`, or nil."
  @spec root_extras() :: {module(), atom()} | nil
  def root_extras, do: Keyword.get(all(), :root_extras)

  @doc "The heap bound in MB of a process the platform starts, 0 for none (`platform/FR-339`)."
  @spec max_heap_mb() :: non_neg_integer()
  def max_heap_mb, do: Keyword.get(all(), :max_heap_mb, 2048)

  @doc "The Oban instance the platform enqueues on."
  @spec oban() :: atom()
  def oban, do: Keyword.get(all(), :oban, Oban)

  @doc "The Oban queues the platform's workers run on (`platform/FR-071`), and its contexts' crontab."
  @spec jobs() :: [queues: keyword(), crontab: [{String.t(), module()}]]
  def jobs do
    layers = [Lagrange.Platform.Kernel | installed_extensions(:default)]

    [
      queues: Enum.flat_map(layers, &Lagrange.Extension.get(&1, :queues)),
      crontab: Enum.flat_map(layers, &Lagrange.Extension.get(&1, :crontab))
    ]
  end

  @doc false
  @spec installed_extensions(:always | :default) :: [module()]
  def installed_extensions(kind) do
    for {app, _description, _version} <- Enum.sort(Application.loaded_applications()),
        extension <- Keyword.get(Lagrange.Config.get_env(app, :lagrange_extensions, []), kind, []),
        do: extension
  end

  @doc false
  @doc deprecated: "Set the keys under `config :lagrange_kernel`. Removed after 2026-12-31."
  @spec platform_keys() :: [atom()]
  def platform_keys,
    do: Enum.filter(@moved, &match?({:ok, _}, Lagrange.Config.fetch_env(:lagrange_platform, &1)))

  @doc false
  @doc deprecated: "Set the keys under `config :lagrange_kernel`. Removed after 2026-12-31."
  @spec adopt_platform_keys() :: :ok
  def adopt_platform_keys do
    for key <- platform_keys() do
      Application.put_env(@app, key, Lagrange.Config.get_env(@app, key))
    end

    :ok
  end
end
