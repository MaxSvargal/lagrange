defmodule Lagrange.Hosting.Extension do
  @moduledoc """
  Hosting generated applications as a product registers it (`platform/FR-034`):
  `{Lagrange.Hosting.Extension, product: MyProduct.HostingPort}`.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Extension

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Routing
  alias Lagrange.Hosting.SandboxSettings
  alias Lagrange.Hosting.Workers

  @impl Lagrange.Extension
  def children(_options) do
    :ok = own_docker_sandboxes()

    [
      Hosting.CredentialProbe.Secrets,
      Routing.Pacing,
      Routing.AuthorizationLedger,
      {Registry, keys: :unique, name: Hosting.StatusWatcher.Registry},
      Hosting.RefusalCollector,
      {DynamicSupervisor, strategy: :one_for_one, name: Hosting.StatusWatcher.Supervisor},
      {Finch, name: Routing.CaddyFinch}
    ] ++ caddy_reconciler() ++ image_builder() ++ boot_recovery()
  end

  # Docker lists only the containers stamped with its owner
  # (`ExSandbox.Mechanism.Docker.owner/0`). The database is what records a
  # sandbox, so two products, or one product's dev and test, on one daemon
  # never reconcile each other's, and a product's slots share theirs.
  defp own_docker_sandboxes do
    repo = Lagrange.Config.get_env(:lagrange_kernel, :repo).config()
    docker = Lagrange.Config.get_env(:ex_sandbox, :docker, [])
    owner = "#{repo[:otp_app]}/#{repo[:database]}"
    Application.put_env(:ex_sandbox, :docker, Keyword.put_new(docker, :owner, owner))
  end

  @impl Lagrange.Extension
  def queues do
    [
      deployment: 2,
      hosting_app_start: 2,
      hosting_cold_start: 5,
      hosting_egress: 1,
      hosting_idle: 1,
      hosting_notifications: 5,
      hosting_reconcile: 1,
      payment_webhooks: 1
    ]
  end

  @impl Lagrange.Extension
  def crontab do
    scrape = "*/#{scrape_minutes()} * * * *"

    [
      {scrape, Workers.RequestActivityScrapeWorker},
      {scrape, Workers.IdleSandboxSweepWorker},
      {"41 * * * *", Hosting.ReapStorage},
      {"* * * * *", Workers.ReleaseSweep},
      {"*/5 * * * *", Workers.SampleGateways},
      {"* * * * *", Workers.GatewayHeartbeat},
      {"* * * * *", Workers.CheckApplications},
      {"*/5 * * * *", Hosting.Reconcile}
    ]
  end

  @impl Lagrange.Extension
  def ash_domains, do: [Hosting, Routing]

  @impl Lagrange.Extension
  def provides, do: [:app_hosting]

  @impl Lagrange.Extension
  def routes do
    quote do
      forward("/gateway/v1", Lagrange.Hosting.Web.AiGateway)
    end
  end

  @impl Lagrange.Extension
  def internal_routes do
    quote do
      get("/internal/tls/authorize", Lagrange.Hosting.Web.TlsAuthorize, [])
      get("/internal/release", Lagrange.Hosting.Web.Release, [])
    end
  end

  @impl Lagrange.Extension
  def endpoint_plugs, do: [{Lagrange.Hosting.Web.ColdStart, []}]

  @impl Lagrange.Extension
  def operator_commands do
    [
      {"db.provisioner", {Lagrange.Hosting.Provisioner, :run},
       "creates or reasserts the sandbox provisioning role and template1's vector"}
    ]
  end

  @impl Lagrange.Extension
  def config_keys do
    [
      {:lagrange_hosting, nil,
       [
         sandbox_mechanisms: [
           type: :map,
           variable: "LAGRANGE_SANDBOX_MECHANISMS",
           not_in: [:test],
           parse: &SandboxSettings.mechanisms/1
         ]
       ]},
      {:ex_sandbox, :gateway_client,
       [
         socket_path: [
           type: :string,
           variable: "LAGRANGE_SANDBOX_GATEWAY_SOCKET",
           parse: &SandboxSettings.socket/1
         ]
       ]},
      {:ex_sandbox, :beam,
       [
         exec_path: [
           type: {:list, :string},
           variable: "LAGRANGE_SANDBOX_TOOLCHAIN",
           parse: &SandboxSettings.exec_path/1
         ],
         extra_ro_binds: [
           type: {:or, [{:list, :string}, nil]},
           variable: "LAGRANGE_SANDBOX_MECHANISMS",
           parse: &SandboxSettings.extra_ro_binds/1
         ],
         exec_env: [
           type: {:or, [{:list, {:tuple, [:string, :string]}}, nil]},
           variable: "LAGRANGE_SANDBOX_MECHANISMS",
           parse: &SandboxSettings.exec_env/1
         ]
       ]},
      {:lagrange_hosting, Hosting.Schema,
       [prewarm_dir: [type: :string, variable: "LAGRANGE_SANDBOX_PREWARM"]]},
      {:lagrange_browser, LagrangeBrowser.BrowserSandbox,
       [host_root: [type: :string, variable: "LAGRANGE_BROWSER_ROOT"]]},
      {:lagrange_hosting, :sandbox_database,
       [
         hostname: [
           type: :string,
           variable: "LAGRANGE_TENANT_DB_HOST",
           former: ["<APP>_DB_HOST"],
           parse: &if(Path.type(&1) == :absolute, do: nil, else: &1)
         ],
         socket_dir: [
           type: :string,
           variable: "LAGRANGE_TENANT_DB_HOST",
           parse: &if(Path.type(&1) == :absolute, do: &1)
         ],
         port: [
           type: :pos_integer,
           variable: "LAGRANGE_TENANT_DB_PORT",
           former: ["<APP>_DB_PORT"],
           parse: &String.to_integer/1
         ],
         username: [
           type: :string,
           variable: "LAGRANGE_TENANT_DB_USERNAME",
           former: ["<APP>_SANDBOX_DB_USERNAME"]
         ]
       ]}
    ]
  end

  @impl Lagrange.Extension
  def boot_checks do
    [
      product_port: &product_port/0,
      prover: fn -> Hosting.Publish.Prover.verify_configured!() end,
      host_preconditions: fn ->
        if env(:verify_host_preconditions, false),
          do: Hosting.HostPreconditions.verify!(),
          else: :ok
      end
    ]
  end

  if Mix.env() == :test do
    @impl Lagrange.Extension
    def suite do
      [
        reaper: Lagrange.Hosting.Suite.SandboxReaper,
        sweeper: Lagrange.Hosting.Suite.DatabaseSweeper
      ]
    end
  end

  defp product_port do
    port = Hosting.Product.impl()

    if Hosting.Product.port?(port),
      do: :ok,
      else:
        {:error,
         "the `:product` option names #{inspect(port)}, not a module implementing " <>
           "`Lagrange.Hosting.Product`. Register it as " <>
           "`{Lagrange.Hosting.Extension, product: MyProduct.HostingPort}`."}
  end

  defp caddy_reconciler do
    if env(Routing.CaddyReconciler, [])[:enabled], do: [Routing.CaddyReconciler], else: []
  end

  defp image_builder do
    if env(:sandbox_image_autobuild, true), do: [Hosting.FullstackImage.Builder], else: []
  end

  defp boot_recovery do
    gateway = Hosting.Registry.gateway_socket()

    cond do
      is_binary(gateway) ->
        [
          {ExSandbox.Mechanism.Gateway,
           socket_path: gateway, on_hello: {Hosting.BootRecovery, :on_hello, []}}
        ]

      env(:recover_sandboxes_at_boot?, true) ->
        [
          Supervisor.child_spec({Task, fn -> Hosting.BootRecovery.run() end},
            id: :recover_sandboxes,
            restart: :temporary
          )
        ]

      true ->
        []
    end
  end

  defp scrape_minutes do
    Workers.RequestActivityScrapeWorker
    |> env([])
    |> Keyword.get(:interval_seconds, 300)
    |> div(60)
    |> max(1)
    |> min(59)
  end

  defp env(key, default), do: Lagrange.Config.get_env(:lagrange_hosting, key, default)
end
