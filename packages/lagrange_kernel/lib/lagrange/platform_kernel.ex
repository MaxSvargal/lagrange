defmodule Lagrange.Platform.Kernel do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The platform services every product runs and never registers
  (`platform/FR-072`): their supervisor, the queues their workers run on
  (`platform/FR-071`) and their contexts' crontab.
  """
  @behaviour Lagrange.Extension

  require Logger

  alias Lagrange.Resource.Secrets.Key, as: SecretKey

  @impl Lagrange.Extension
  def children(_options), do: [Lagrange.Platform.Supervisor]

  @impl Lagrange.Extension
  def queues do
    [
      tenant_work: 10,
      notifications: 5,
      identity_mail: 2,
      effects: 5,
      metering_write: 10,
      tenancy_reconcile: 1,
      tenant_purge: 1,
      content_backfill: 1,
      maintenance: 1
    ]
  end

  @impl Lagrange.Extension
  def crontab do
    Lagrange.Tenancy.crontab() ++
      Lagrange.Accounts.crontab() ++
      Lagrange.Operators.crontab() ++
      [{"41 3 * * *", Lagrange.Platform.InvariantReconciler}]
  end

  @impl Lagrange.Extension
  def provides, do: [:metering]

  @impl Lagrange.Extension
  def operator_commands do
    commands = Lagrange.Operators.Commands

    [
      {"operators.create", {commands, :create},
       "creates an operator and prints its enrollment link"},
      {"operators.enable", {commands, :enable},
       "re-enables an operator with a new enrollment link"},
      {"operators.disable", {commands, :disable}, "disables an operator and revokes its tokens"},
      {"operators.backfill_studio_accounts", {commands, :backfill_studio_accounts},
       "gives each operator without a studio account one in the house tenant"},
      {"operators.grant_agent_configuration", {commands, :grant_agent_configuration},
       "lets an operator publish agent profiles, tier bindings and plan caps"},
      {"operators.revoke_agent_configuration", {commands, :revoke_agent_configuration},
       "takes the agent-configuration permission away from an operator"},
      {"telegram.register", {Lagrange.Accounts.Notification.Telegram, :register},
       "points the Telegram bot's updates at this release's webhook"}
    ]
  end

  @impl Lagrange.Extension
  def boot do
    case Lagrange.Platform.Release.rename_workers() do
      {:ok, line} -> Logger.info("boot: rename_workers -- #{line}")
      {:error, reason} -> Logger.warning("boot: rename_workers failed: #{inspect(reason)}")
    end

    :ok
  rescue
    error -> Logger.warning("boot: rename_workers failed: #{Exception.message(error)}")
  end

  @env Mix.env()

  @impl Lagrange.Extension
  def boot_checks,
    do: [mailer: fn -> mailer(@env) end, secret_key: fn -> secret_key(@env) end]

  @doc false
  # `platform/FR-280`: the platform secret key, and the previous one when set,
  # decode to 32 bytes and are cached; production refuses to start otherwise.
  @spec secret_key(atom()) :: :ok | {:warn | :error, String.t()}
  def secret_key(env) do
    configured = Lagrange.Config.get_env(:lagrange_resource, Lagrange.Resource.Secrets, [])

    with :ok <- SecretKey.check(configured[:key], "LAGRANGE_SECRET_KEY"),
         :ok <- previous_key(configured[:previous_key]) do
      SecretKey.warm()
    else
      {:error, problem} when env == :prod -> {:error, problem}
      {:error, problem} -> {:warn, problem}
    end
  end

  defp previous_key(nil), do: :ok
  defp previous_key(encoded), do: SecretKey.check(encoded, "LAGRANGE_SECRET_PREVIOUS_KEY")

  @doc false
  @spec mailer(atom()) :: :ok | {:warn | :error, String.t()}
  def mailer(env) do
    credential = Lagrange.Mailer.UnisenderGo.Credential
    adapter = Lagrange.Config.get_env(:lagrange_kernel, Lagrange.Mailer, [])[:adapter]

    problem =
      cond do
        adapter in [nil, Swoosh.Adapters.Local] ->
          "no production mail adapter: set `config :lagrange_kernel, Lagrange.Mailer, adapter:`"

        adapter == Lagrange.Mailer.UnisenderGo and credential.key() == :error ->
          "#{credential.key_variable()} is unset; #{inspect(adapter)} cannot send mail"

        adapter == Lagrange.Mailer.Relay and not Lagrange.Mailer.Relay.configured?() ->
          "#{Lagrange.Mailer.Relay.password_variable()} is unset; #{inspect(adapter)} cannot send mail"

        true ->
          nil
      end

    cond do
      problem == nil -> :ok
      env == :prod -> {:error, problem}
      true -> {:warn, problem}
    end
  end

  @impl Lagrange.Extension
  def config_keys do
    [
      {:lagrange_kernel, nil,
       [
         identity_base_url: [
           type: :string,
           variable: "LAGRANGE_BASE_URL",
           required_in: [:prod],
           example: "https://example.com",
           former: ["IDENTITY_BASE_URL", "<APP>_BASE_URL"]
         ],
         admin_base_url: [
           type: :string,
           variable: "LAGRANGE_ADMIN_HOST",
           former: ["<APP>_ADMIN_HOST"],
           parse: &("https://" <> &1)
         ],
         identity_from: [
           type: {:tuple, [:string, :string]},
           variable: "LAGRANGE_IDENTITY_FROM",
           former: ["IDENTITY_FROM", "<APP>_IDENTITY_FROM"],
           required_in: [:prod],
           example: "Example <noreply@example.com>",
           parse: &Lagrange.Mailer.Identity.parse/1
         ],
         token_signing_secret: [
           type: :string,
           variable: "LAGRANGE_TOKEN_SIGNING_SECRET",
           former: ["TOKEN_SIGNING_SECRET", "<APP>_TOKEN_SIGNING_SECRET"],
           required_in: [:prod]
         ],
         confirmation_link_on_screen: [
           type: :boolean,
           variable: "LAGRANGE_CONFIRMATION_LINK_ON_SCREEN",
           former: ["<APP>_CONFIRMATION_LINK_ON_SCREEN"],
           parse: &(&1 == "true")
         ],
         operator_password_auth?: [
           type: :boolean,
           variable: "LAGRANGE_ADMIN_PASSWORD_AUTH",
           former: ["<APP>_ADMIN_PASSWORD_AUTH"],
           parse: &(&1 == "true")
         ]
       ]},
      {:lagrange_kernel, Lagrange.Accounts.Notification.Telegram,
       [
         bot_username: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_TELEGRAM_BOT_USERNAME",
           former: ["TELEGRAM_BOT_USERNAME"]
         ],
         webhook_secret: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_TELEGRAM_WEBHOOK_SECRET",
           former: ["TELEGRAM_WEBHOOK_SECRET"]
         ],
         operator_chat_id: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_OPERATOR_TELEGRAM_CHAT_ID",
           former: ["<APP>_OPERATOR_TELEGRAM_CHAT_ID"]
         ]
       ]},
      {:lagrange_kernel, Lagrange.Platform.Release.RehearsalExport,
       [recipient: [type: {:or, [:string, nil]}, variable: "LAGRANGE_REHEARSAL_RECIPIENT"]]},
      {:lagrange_kernel, Lagrange.Platform, [max_heap_mb: [type: :non_neg_integer]]},
      {:lagrange_kernel, Lagrange.Platform.Drain,
       [
         start_paused: [
           type: :boolean,
           variable: "LAGRANGE_JOBS_START_PAUSED",
           former: ["<APP>_JOBS_START_PAUSED"],
           parse: &(&1 == "1")
         ]
       ]},
      {:lagrange_kernel, Lagrange.Metering.Changes.DeidentifyTenantRecords,
       [
         key: [
           type: :string,
           variable: "LAGRANGE_DEIDENTIFICATION_KEY",
           required_in: [:prod],
           former: ["METERING_DEIDENTIFICATION_KEY", "<APP>_DEIDENTIFICATION_KEY"]
         ]
       ]},
      {:lagrange_resource, Lagrange.Resource.Secrets,
       [
         key: [
           type: :string,
           variable: "LAGRANGE_SECRET_KEY",
           required_in: [:prod],
           example: Base.encode64(<<0::256>>)
         ],
         previous_key: [type: :string, variable: "LAGRANGE_SECRET_PREVIOUS_KEY"]
       ]},
      Lagrange.Mailer.UnisenderGo.Credential.config_keys(),
      Lagrange.Mailer.Relay.config_keys()
    ] ++ repo_rows() ++ endpoint_rows()
  end

  # The suite's platform secret key: fixed so fixtures open on every machine,
  # never a host's (`platform/FR-280`).
  @suite_secret_key "BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc="

  @impl Lagrange.Extension
  def suite do
    [
      config: [
        {:bcrypt_elixir, :log_rounds, 1},
        {:swoosh, :api_client, false},
        {:opentelemetry, :traces_exporter, :none},
        {:lagrange_resource, Lagrange.Verification.Runtime, [mode: :assert]},
        {:lagrange_kernel, Lagrange.Mailer, [adapter: Lagrange.Mailer.CaptureAdapter]},
        {:lagrange_kernel, :token_signing_secret, "test-only-token-signing-secret-000"},
        {:lagrange_kernel, :identity_base_url, "http://localhost:4200"},
        {:lagrange_kernel, :identity_from, {"Lagrange (test)", "noreply@lagrange.test"}},
        {:lagrange_kernel, Lagrange.Metering.Changes.DeidentifyTenantRecords,
         [key: "test-only-metering-deidentification-key"]},
        {:lagrange_resource, Lagrange.Resource.Secrets, [key: @suite_secret_key]}
      ]
    ]
  end

  defp repo_rows do
    case Lagrange.Config.get_env(:lagrange_kernel, :repo) do
      nil ->
        []

      repo ->
        [
          {repo.config()[:otp_app], repo,
           [
             url: [
               type: :string,
               variable: "DATABASE_URL",
               required_in: [:prod],
               not_in: [:test],
               example: "ecto://example:example@localhost/example_prod"
             ],
             pool_size: [
               type: {:or, [:pos_integer, {:in, [:derived]}, :mfa]},
               variable: "POOL_SIZE",
               parse: &String.to_integer/1
             ],
             socket_options: [type: {:list, :atom}, variable: "ECTO_IPV6", parse: &ip_family/1]
           ]}
        ]
    end
  end

  defp endpoint_rows do
    with endpoint when endpoint != nil <- Lagrange.Config.get_env(:lagrange_web_kit, :endpoint),
         app when app != nil <- Application.get_application(endpoint) do
      [
        {:lagrange_web_kit, nil,
         [domains: [type: {:list, :string}, variable: "LAGRANGE_DOMAINS", parse: &domains/1]]},
        {app, endpoint,
         [
           secret_key_base: [type: :string, variable: "SECRET_KEY_BASE", required_in: [:prod]],
           url: [type: :keyword_list, variable: "LAGRANGE_DOMAINS", parse: &first_domain_url/1],
           url: [type: :keyword_list, variable: "PHX_HOST", parse: &public_url/1],
           http: [type: :keyword_list, variable: "PORT", parse: &listen/1],
           http: [
             type: :keyword_list,
             variable: "LAGRANGE_HTTP_BIND",
             former: ["<APP>_HTTP_BIND"],
             parse: &bind/1
           ],
           server: [type: :boolean, variable: "PHX_SERVER", parse: fn _set -> true end]
         ]}
      ]
    else
      nil -> []
    end
  end

  defp domains(value) do
    value
    |> String.split(",")
    |> Enum.map(&(&1 |> String.trim() |> String.downcase()))
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
    |> case do
      [] -> nil
      hosts -> hosts
    end
  end

  defp first_domain_url(value) do
    case domains(value) do
      [first | _rest] -> public_url(first)
      nil -> nil
    end
  end

  defp ip_family(value), do: if(value in ~w(true 1), do: [:inet6], else: [])
  defp public_url(host), do: [host: host, port: 443, scheme: "https"]
  defp listen(port), do: [ip: {0, 0, 0, 0, 0, 0, 0, 0}, port: String.to_integer(port)]

  defp bind(address) do
    case :inet.parse_address(String.to_charlist(String.trim(address))) do
      {:ok, ip} ->
        [ip: ip]

      {:error, :einval} ->
        raise ArgumentError, "LAGRANGE_HTTP_BIND is not an IP address: #{address}"
    end
  end
end
