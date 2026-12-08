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
      Hosting.WriteHold.Cache,
      Routing.Pacing,
      Routing.AuthorizationLedger,
      {Registry, keys: :unique, name: Hosting.StatusWatcher.Registry},
      {Registry, keys: :duplicate, name: Hosting.Web.ColdStart.Holds},
      Hosting.RefusalCollector,
      Hosting.StartGate,
      {DynamicSupervisor, strategy: :one_for_one, name: Hosting.StatusWatcher.Supervisor},
      {Finch, name: Routing.CaddyFinch},
      Hosting.GatewayAdoption
    ] ++ mail_gate() ++ caddy_reconciler() ++ image_builder() ++ boot_recovery()
  end

  @doc """
  The release command the gateway step runs after a switch to a gateway that
  passed its probe (`deployment/FR-225`): starts the gateway client at
  `socket_path` and moves the platform's own running sandboxes to it. Answers
  `Lagrange.Hosting.GatewayAdoption.run/2`'s report, whose `:summary` reads
  `moved M of N`.
  """
  @spec adopt_gateway(String.t(), keyword()) :: Hosting.GatewayAdoption.report()
  def adopt_gateway(socket_path, opts \\ []), do: Hosting.GatewayAdoption.run(socket_path, opts)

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
      hosting_mail: 1,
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
      {"* * * * *", Hosting.Mail.Release},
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
      forward("/sms/v1", Lagrange.Hosting.Sms)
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
  def rehearsal_rewrites,
    do: [{"reencrypt_credentials", &Hosting.ReencryptCredentials.rehearsal_rewrite/2}]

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
         ],
         evict_production_under_pressure: [
           type: :boolean,
           variable: "LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE",
           parse: &(&1 not in ~w(0 false)),
           default: true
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
           required_in: [:prod],
           example: "localhost",
           parse: &if(Path.type(&1) == :absolute, do: nil, else: &1)
         ],
         socket_dir: [
           type: :string,
           variable: "LAGRANGE_TENANT_DB_HOST",
           former: ["<APP>_DB_HOST"],
           required_in: [:prod],
           example: "localhost",
           parse: &if(Path.type(&1) == :absolute, do: &1)
         ],
         port: [
           type: :pos_integer,
           variable: "LAGRANGE_TENANT_DB_PORT",
           former: ["<APP>_DB_PORT"],
           required_in: [:prod],
           example: "5432",
           parse: &String.to_integer/1
         ],
         username: [
           type: :string,
           variable: "LAGRANGE_TENANT_DB_USERNAME",
           former: ["<APP>_SANDBOX_DB_USERNAME"]
         ],
         password: [
           type: :string,
           variable: "LAGRANGE_SANDBOX_DB_PASSWORD",
           former: ["<APP>_SANDBOX_DB_PASSWORD"],
           required_in: [:prod]
         ],
         maintenance_database: [type: :string, default: "postgres"]
       ]},
      {:ash_sandbox, AshSandbox.EncryptedSecret,
       [
         key: [
           type: :string,
           variable: "SANDBOX_CREDENTIAL_KEY",
           required_in: [:prod],
           example: Base.encode64(<<0::256>>)
         ]
       ]}
    ] ++ deployment_rows()
  end

  defp deployment_rows do
    [
      {:lagrange_hosting, nil,
       [
         blueprint_secret_defaults: [
           type: :map,
           variable: "LAGRANGE_DEMO_STRIPE_SECRET_KEY",
           former: ["<APP>_DEMO_STRIPE_SECRET_KEY"],
           parse: &%{"STRIPE_SECRET_KEY" => &1}
         ]
       ]},
      {:lagrange_hosting, Routing,
       [
         base_domain: [
           type: :string,
           variable: "LAGRANGE_BASE_DOMAIN",
           former: ["<APP>_BASE_DOMAIN"]
         ],
         platform_origins: [
           type: {:list, :string},
           variable: "LAGRANGE_PLATFORM_ORIGINS",
           former: ["PLATFORM_ORIGINS"],
           parse: &origins/1
         ]
       ]},
      {:lagrange_hosting, Routing.CaddyClient,
       [
         admin_socket: [
           type: :string,
           variable: "LAGRANGE_CADDY_ADMIN_SOCKET",
           former: ["<APP>_CADDY_ADMIN_SOCKET"]
         ],
         platform_upstreams: [
           type: {:list, :string},
           variable: "LAGRANGE_PLATFORM_UPSTREAM",
           former: ["<APP>_PLATFORM_UPSTREAM"],
           parse: &String.split/1
         ],
         instance: [type: :string, variable: "LAGRANGE_INSTANCE"]
       ]},
      {:lagrange_hosting, Routing.CaddyReconciler,
       [
         enabled: [
           type: :boolean,
           variable: "LAGRANGE_CADDY_RECONCILER",
           former: ["<APP>_CADDY_RECONCILER"],
           parse: &if(&1 in ~w(0 false), do: false)
         ]
       ]},
      {:lagrange_hosting, Routing.RouteSource,
       [
         sandbox_host: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_SANDBOX_HOST_FROM_PROXY",
           former: ["<APP>_SANDBOX_HOST_FROM_PROXY"]
         ]
       ]},
      {:lagrange_hosting, Hosting.StripeConnect,
       [
         client_id: [
           type: :string,
           variable: "LAGRANGE_STRIPE_CONNECT_CLIENT_ID",
           former: ["<APP>_STRIPE_CONNECT_CLIENT_ID"]
         ],
         secret_key: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_STRIPE_CONNECT_SECRET_KEY",
           former: ["<APP>_STRIPE_CONNECT_SECRET_KEY"]
         ]
       ]},
      {:lagrange_hosting, Hosting.ReapStorage,
       [
         reclaim?: [
           type: :boolean,
           variable: "LAGRANGE_SANDBOX_REAP_RECLAIM",
           former: ["<APP>_SANDBOX_REAP_RECLAIM"],
           parse: &(&1 == "true"),
           default: false
         ],
         grace_seconds: [
           type: :pos_integer,
           variable: "LAGRANGE_SANDBOX_REAP_GRACE_SECONDS",
           former: ["<APP>_SANDBOX_REAP_GRACE_SECONDS"],
           parse: &String.to_integer/1,
           default: 604_800
         ],
         retention_days: [
           type: :pos_integer,
           variable: "LAGRANGE_SANDBOX_REAP_RETENTION_DAYS",
           former: ["<APP>_SANDBOX_REAP_RETENTION_DAYS"],
           parse: &String.to_integer/1,
           default: 30
         ]
       ]},
      {:lagrange_hosting, Workers.IdleSandboxSweepWorker,
       [
         enabled?: [
           type: :boolean,
           variable: "LAGRANGE_IDLE_STOP_ENABLED",
           former: ["<APP>_IDLE_STOP_ENABLED"],
           not_in: [:test],
           parse: &(&1 == "true")
         ]
       ]},
      {:lagrange_hosting, Hosting.Beam.Eviction,
       [
         evict_idle_ms: [
           type: :non_neg_integer,
           variable: "LAGRANGE_EVICT_IDLE_MS",
           parse: &String.to_integer/1,
           default: 600_000
         ],
         evict_production_idle_ms: [
           type: :non_neg_integer,
           variable: "LAGRANGE_EVICT_PRODUCTION_IDLE_MS",
           parse: &String.to_integer/1,
           default: 86_400_000
         ],
         evict_floor_ms: [
           type: :non_neg_integer,
           variable: "LAGRANGE_EVICT_FLOOR_MS",
           parse: &String.to_integer/1,
           default: 300_000
         ],
         rewarm_spare_mb: [
           type: :non_neg_integer,
           variable: "LAGRANGE_REWARM_SPARE_MB",
           parse: &String.to_integer/1,
           default: 1024
         ],
         rewarm_visited_within_ms: [
           type: :non_neg_integer,
           variable: "LAGRANGE_REWARM_VISITED_WITHIN_HOURS",
           parse: &(String.to_integer(&1) * 3_600_000),
           default: 86_400_000
         ]
       ]},
      {:lagrange_hosting, Hosting.Web.ColdStart,
       [
         hold_ms: [
           type: :non_neg_integer,
           variable: "LAGRANGE_COLD_START_HOLD_MS",
           parse: &String.to_integer/1,
           default: 8_000
         ],
         webhook_hold_ms: [
           type: :non_neg_integer,
           variable: "LAGRANGE_COLD_START_WEBHOOK_HOLD_MS",
           parse: &String.to_integer/1,
           default: 25_000
         ],
         snapshot_max_bytes: [
           type: :non_neg_integer,
           variable: "LAGRANGE_SNAPSHOT_MAX_BYTES",
           parse: &String.to_integer/1,
           default: 5_000_000
         ]
       ]},
      {:lagrange_hosting, Hosting.StartGate,
       [
         limit: [
           type: :pos_integer,
           variable: "LAGRANGE_SANDBOX_START_LIMIT",
           parse: &String.to_integer/1
         ],
         memory_floor_mb: [
           type: :pos_integer,
           variable: "LAGRANGE_SANDBOX_START_MEMORY_FLOOR_MB",
           parse: &String.to_integer/1
         ]
       ]},
      {:lagrange_hosting, Workers.RequestActivityScrapeWorker,
       [
         interval_seconds: [
           type: :pos_integer,
           variable: "LAGRANGE_REQUEST_SCRAPE_INTERVAL_SECONDS",
           former: ["<APP>_REQUEST_SCRAPE_INTERVAL_SECONDS"],
           parse: &String.to_integer/1
         ]
       ]},
      {:lagrange_hosting, Hosting.StoreSnapshot,
       [
         root: [
           type: :string,
           variable: "LAGRANGE_SNAPSHOT_ROOT",
           former: ["<APP>_SNAPSHOT_ROOT"]
         ],
         depth: [
           type: :pos_integer,
           variable: "LAGRANGE_SNAPSHOT_DEPTH",
           former: ["<APP>_SNAPSHOT_DEPTH"],
           parse: &String.to_integer/1
         ]
       ]},
      {:lagrange_hosting, Hosting.DataStore,
       [
         pg_bin_dir: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_PG_BIN_DIR",
           former: ["<APP>_PG_BIN_DIR"]
         ],
         dump_host: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_SNAPSHOT_DB_HOST",
           former: ["<APP>_SNAPSHOT_DB_HOST"]
         ],
         dump_port: [
           type: {:or, [:pos_integer, nil]},
           variable: "LAGRANGE_SNAPSHOT_DB_PORT",
           former: ["<APP>_SNAPSHOT_DB_PORT"],
           parse: &String.to_integer/1
         ]
       ]},
      {:lagrange_hosting, Hosting.AiGateway,
       [
         anthropic_key: [
           type: :string,
           variable: "LAGRANGE_AI_ANTHROPIC_KEY",
           former: ["<APP>_AI_ANTHROPIC_KEY"],
           parse: &String.trim/1
         ],
         openai_key: [
           type: :string,
           variable: "LAGRANGE_AI_OPENAI_KEY",
           former: ["<APP>_AI_OPENAI_KEY"],
           parse: &String.trim/1
         ]
       ]},
      {:lagrange_hosting, Hosting.Mail,
       [
         gate_host: [type: :string, variable: "LAGRANGE_MAIL_GATE_HOST"],
         gate_port: [
           type: :pos_integer,
           variable: "LAGRANGE_MAIL_GATE_PORT",
           parse: &String.to_integer/1
         ],
         bind: [type: :string, variable: "LAGRANGE_MAIL_GATE_BIND"],
         application_domain: [type: :string, variable: "LAGRANGE_MAIL_APPLICATION_DOMAIN"],
         relay_username: [type: :string, variable: "LAGRANGE_MAIL_GATE_RELAY_USERNAME"],
         relay_password: [type: :string, variable: "LAGRANGE_MAIL_GATE_RELAY_PASSWORD"]
       ]},
      {:lagrange_hosting, Hosting.Sms,
       [url: [type: :string, variable: "LAGRANGE_SMS_URL", parse: &String.trim/1]]},
      {:lagrange_hosting, Hosting.AiToken,
       [
         gateway_url: [
           type: :string,
           variable: "LAGRANGE_AI_GATEWAY_URL",
           former: ["<APP>_AI_GATEWAY_URL"],
           parse: &String.trim/1
         ]
       ]},
      {:lagrange_hosting, Hosting.FullstackImage,
       [
         rebuild: [
           type: :boolean,
           variable: "LAGRANGE_SANDBOX_IMAGE_REBUILD",
           former: ["<APP>_SANDBOX_IMAGE_REBUILD"],
           parse: &(&1 in ~w(1 true))
         ]
       ]},
      {:lagrange_hosting, Hosting.ReencryptCredentials,
       [
         previous_key: [
           type: :string,
           variable: "LAGRANGE_SANDBOX_CREDENTIAL_KEY_PREVIOUS",
           former: ["SANDBOX_CREDENTIAL_KEY_PREVIOUS"]
         ]
       ]}
    ]
  end

  defp origins(list) do
    list
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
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

  defp mail_gate, do: if(Hosting.Mail.enabled?(), do: [Hosting.Mail.Gate], else: [])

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
           socket_path: gateway, on_hello: {Hosting.BootRecovery, :on_hello, []}},
          Hosting.Beam.Links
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
