defmodule LagrangeWeb.Extension do
  @moduledoc """
  The web kit as a product registers it (`web-shell/FR-431`): the identity
  announcement, the sign-in and v1 API counters, the loopback
  `LagrangeWeb.InternalEndpoint` when its port is configured, and the v1
  JSON API under `/api/v1`, the experiment declarations' boot check, the
  `LAGRANGE_EXPERIMENTS` setting and the assignment plug (`web-shell/FR-1950`,
  `web-shell/FR-1951`). A product without an
  `extensions` section runs it by default.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Extension

  alias LagrangeWeb.InternalEndpoint

  @impl Lagrange.Extension
  def children(_options) do
    [
      LagrangeWeb.IdentityAnnouncement,
      {LagrangeWeb.Auth.Throttle.Counter, clean_period: :timer.minutes(1)},
      {LagrangeWeb.Api.RateLimit.Counter, clean_period: :timer.minutes(1)}
    ] ++ internal_endpoint()
  end

  defp internal_endpoint do
    config = Lagrange.Config.get_env(:lagrange_web_kit, InternalEndpoint, [])

    if get_in(config, [:http, :port]) do
      InternalEndpoint.Guard.verify!(config)
      [InternalEndpoint]
    else
      []
    end
  end

  @impl Lagrange.Extension
  def routes do
    quote do
      pipeline :lagrange_api_v1 do
        plug LagrangeWeb.Api.Bearer, public: [{"GET", ["api", "v1", "open_api"]}]
        plug LagrangeWeb.Api.RateLimit
        plug LagrangeWeb.Api.Idempotency
      end

      scope "/api/v1", LagrangeWeb.Api do
        pipe_through :lagrange_api_v1

        get "/runs/:id/events", RunEventsController, :show
        post "/gates/:id/:action", GateAnswerController, :create
        forward "/", Actions
      end
    end
  end

  @impl Lagrange.Extension
  def endpoint_plugs, do: [{LagrangeWeb.Experiments.Plug, []}]

  @impl Lagrange.Extension
  def boot_checks, do: [experiments: &LagrangeWeb.Experiments.Config.check/0]

  @impl Lagrange.Extension
  def config_keys do
    [
      {:lagrange_web_kit, LagrangeWeb.Experiments,
       [
         conclusions: [
           type: {:list, {:tuple, [:string, :string]}},
           variable: "LAGRANGE_EXPERIMENTS",
           parse: &LagrangeWeb.Experiments.Config.parse/1,
           default: []
         ]
       ]}
      | endpoint_keys()
    ]
  end

  defp endpoint_keys do
    with endpoint when endpoint != nil <- Lagrange.Config.get_env(:lagrange_web_kit, :endpoint),
         app when app != nil <- Application.get_application(endpoint) do
      [
        {app, endpoint,
         [
           check_origin: [
             type: {:or, [:mfa, :boolean, {:list, :string}]},
             variable: "LAGRANGE_DOMAINS",
             parse: &listed_origin_check(app, endpoint, &1)
           ]
         ]}
      ]
    else
      nil -> []
    end
  end

  defp listed_origin_check(app, endpoint, domains) do
    own = Lagrange.Config.get_env(app, endpoint, [])

    if String.trim(domains) != "" and not Keyword.has_key?(own, :check_origin),
      do: {LagrangeWebKit.Origin, :listed?, [endpoint]}
  end

  @impl Lagrange.Extension
  def boot, do: LagrangeWeb.Api.OpenApi.load_calculations()
end
