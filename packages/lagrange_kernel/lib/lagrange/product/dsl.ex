defmodule Lagrange.Product.Dsl do
  @moduledoc """
  The sections of a product declaration (`platform/FR-035`): `identity`, `engine`,
  `tenancy` and `billing` (`platform/FR-102`), `sign_in` (`accounts/FR-059`), `notifications`, `guidance`, `meters`, `inbound`, `capabilities`
  (`platform/FR-037`), `extensions` (`platform/FR-072`), `names` (`platform/FR-084`)
  and `departures` (`platform/FR-093`) and `locales` (`accounts/FR-010`), and
  `integrations` (`platform/FR-295`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Product.{Capability, Channel, Departure, Extension, Kind, Locale, Meter, Source}
  alias Lagrange.Product.{Direction, Provider, Subject}
  alias Lagrange.Product.{Transformers, Verifiers}

  @identity %Spark.Dsl.Section{
    name: :identity,
    describe: "Who the product is to the people it serves.",
    examples: [
      """
      identity do
        name "Shop Floor"
        currency :usd
      end
      """
    ],
    schema: [
      name: [type: :string, required: true, doc: "The product's name, as a person reads it."],
      theme: [type: :atom, doc: "The theme the product's pages render in."],
      home: [
        type: :string,
        default: "/",
        doc: "Where a person lands after picking, joining or creating an organization."
      ],
      currency: [type: :atom, required: true, doc: "The default currency, as `:usd`."],
      authority: [
        type: {:behaviour, Lagrange.Accounts.Authority},
        doc:
          "A `Lagrange.Accounts.Authority` the platform's member actions also ask (`accounts/FR-056`)."
      ]
    ]
  }

  @sign_in %Spark.Dsl.Section{
    name: :sign_in,
    describe: "How a person signs in to the product (`accounts/FR-059`).",
    examples: [
      """
      sign_in do
        methods [:passkey]
        registration :invitation
      end
      """
    ],
    schema: [
      methods: [
        type: {:list, {:one_of, [:password, :passkey, :magic_link]}},
        default: [:password, :passkey],
        doc:
          "The sign-in methods offered; the rest answer as unknown paths and refuse. " <>
            "`:magic_link` is accepted and ignored: the platform has no magic-link sign-in."
      ],
      registration: [
        type: {:one_of, [:open, :invitation]},
        default: :open,
        doc: "`:invitation` admits only a person a pending invitation names."
      ],
      address_limit: [
        type: :keyword_list,
        keys: [
          attempts: [type: :pos_integer, required: true],
          minutes: [type: {:in, 1..60}, required: true]
        ],
        doc:
          "Sign-in attempts one address takes within `minutes` (at most 60), in place of " <>
            "the platform's 50 an hour (`accounts/FR-082`)."
      ]
    ]
  }

  @engine %Spark.Dsl.Section{
    name: :engine,
    describe: "What the engine runs for the product.",
    examples: [
      """
      engine do
        pipelines MyApp.Pipelines
      end
      """
    ],
    schema: [
      pipelines: [type: :module, doc: "The registry of the pipelines a run can take."],
      event_sinks: [
        type: {:list, :module},
        doc: "The modules the engine's outward events are published through."
      ]
    ]
  }

  @tenancy %Spark.Dsl.Section{
    name: :tenancy,
    describe: "How the product's tenants live.",
    examples: [
      """
      tenancy do
        participants [MyApp.Tenancy.Archive]
      end
      """
    ],
    schema: [
      participants: [
        type: {:list, :module},
        doc: "The tenant lifecycle's participants, in place of those the packages name."
      ]
    ]
  }

  @billing %Spark.Dsl.Section{
    name: :billing,
    describe: "How the product charges.",
    examples: [
      """
      billing do
        payments LagrangePayments.Providers.Stripe
      end
      """
    ],
    schema: [
      payments: [
        type: :module,
        doc: "The payment provider module the billing extension charges through."
      ],
      cache_read_weight: [
        type: {:custom, __MODULE__, :weight, []},
        doc:
          "What one platform-funded cache-read token counts in credit usage, in `(0, 1]` of an ordinary input token; full weight when unset (`metering/FR-043`)."
      ]
    ]
  }

  @names %Spark.Dsl.Section{
    name: :names,
    describe: "Departures from the names the app name derives.",
    examples: [
      """
      names do
        test_database "shop_test"
      end
      """
    ],
    schema: [
      role: [type: :string, doc: "The database role the product connects as."],
      provisioner_role: [
        type: :string,
        doc: "The role that provisions tenant databases. The host playbook renders this name."
      ],
      database: [type: :string, doc: "The production database."],
      test_database: [type: :string, doc: "The test database a named server holds."]
    ]
  }

  @subject %Spark.Dsl.Entity{
    name: :subject,
    describe: "A notification subject a person can turn on or off.",
    examples: ["subject :report_failed, sender: MyApp.Senders.ReportFailed, default: [:email]"],
    target: Subject,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      sender: [type: :module, required: true, doc: "The module that sends its notification."],
      default: [
        type: {:or, [:boolean, {:list, :atom}]},
        default: false,
        doc:
          "The channels it goes on before a person answers: `true` is `[:email]`, `false` is none (`accounts/FR-092`)."
      ],
      urgent?: [
        type: :boolean,
        default: false,
        doc: "Whether linking a messenger chat switches it on there (`accounts/FR-045`)."
      ]
    ]
  }

  @channel %Spark.Dsl.Entity{
    name: :channel,
    describe: "A channel notifications leave through.",
    examples: ["channel :in_app, adapter: Lagrange.Accounts.Notification.InApp"],
    target: Channel,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      adapter: [
        type: :module,
        required: true,
        doc: "The module that delivers, an `Lagrange.Accounts.Notification.Channel`."
      ]
    ]
  }

  @notifications %Spark.Dsl.Section{
    name: :notifications,
    describe: "The notification subjects, besides the platform's own, and the channels.",
    examples: [
      """
      notifications do
        subject :report_failed, sender: MyApp.Senders.ReportFailed
        channel :in_app, adapter: Lagrange.Accounts.Notification.InApp
      end
      """
    ],
    entities: [@subject, @channel]
  }

  @kind %Spark.Dsl.Entity{
    name: :kind,
    describe: "A guidance kind.",
    examples: ["kind :house_style"],
    target: Kind,
    args: [:name],
    schema: [name: [type: :atom, required: true]]
  }

  @guidance %Spark.Dsl.Section{
    name: :guidance,
    describe: "The guidance kinds, in the order a person is asked.",
    examples: [
      """
      guidance do
        kind :house_style
      end
      """
    ],
    entities: [@kind]
  }

  @meter %Spark.Dsl.Entity{
    name: :meter,
    describe: "A quantity the product meters.",
    examples: ["meter :requests, unit: :request"],
    target: Meter,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      unit: [type: :atom, required: true, doc: "One of `Lagrange.Product.units/0`."]
    ]
  }

  @meters %Spark.Dsl.Section{
    name: :meters,
    describe: "The meters, in the order they are reported.",
    examples: [
      """
      meters do
        meter :input_tokens, unit: :token
        meter :requests, unit: :request
      end
      """
    ],
    entities: [@meter]
  }

  @source %Spark.Dsl.Entity{
    name: :source,
    describe: "An inbound webhook source.",
    examples: ["source :telegram, verifier: MyApp.Inbound.Telegram"],
    target: Source,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      verifier: [type: :module, required: true, doc: "An `Lagrange.Webhooks.Inbound` module."]
    ]
  }

  @inbound %Spark.Dsl.Section{
    name: :inbound,
    describe: "The inbound webhook sources.",
    examples: [
      """
      inbound do
        source :telegram, verifier: MyApp.Inbound.Telegram
      end
      """
    ],
    entities: [@source]
  }

  @direction %Spark.Dsl.Entity{
    name: :direction,
    describe: "A kind of outside message besides the platform's `:sms` and `:mail`.",
    examples: ["direction :pager, adapter: MyApp.Integrations.Pager"],
    target: Direction,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      adapter: [
        type: :module,
        required: true,
        doc: "A `Lagrange.Integrations.Direction` that validates the direction's messages."
      ],
      use: [
        type: {:in, [:deliver, :call]},
        default: :deliver,
        doc:
          "`:call` when its providers are called through `Lagrange.Integrations.use/4`, not delivered to."
      ]
    ]
  }

  @provider %Spark.Dsl.Entity{
    name: :provider,
    describe: "An outside provider an organization may connect to.",
    examples: ["provider :acme_sms, direction: :sms, adapter: MyApp.Integrations.AcmeSms"],
    target: Provider,
    args: [:name],
    schema: [
      name: [type: :atom, required: true],
      direction: [type: :atom, required: true, doc: "The direction the provider carries."],
      adapter: [
        type: :module,
        required: true,
        doc: "The `Lagrange.Integrations.Provider` that checks, and delivers or is called."
      ],
      stub?: [
        type: :boolean,
        default: false,
        doc: "Offered and used in development and test only, never in production."
      ]
    ]
  }

  @integrations %Spark.Dsl.Section{
    name: :integrations,
    describe:
      "The outside providers organizations connect to, and the product's own directions (`platform/FR-295`).",
    examples: [
      """
      integrations do
        provider :acme_sms, direction: :sms, adapter: MyApp.Integrations.AcmeSms
      end
      """
    ],
    entities: [@direction, @provider]
  }

  @capability %Spark.Dsl.Entity{
    name: :capability,
    describe: "A capability the product owns, as `:app_hosting`.",
    examples: ["capability :app_hosting"],
    target: Capability,
    args: [:name],
    schema: [name: [type: :atom, required: true]]
  }

  @capabilities %Spark.Dsl.Section{
    name: :capabilities,
    describe: "The capabilities whose processes, queues and routes the release holds.",
    examples: [
      """
      capabilities do
        capability :app_hosting
      end
      """
    ],
    entities: [@capability]
  }

  @extension %Spark.Dsl.Entity{
    name: :extension,
    describe: "A `Lagrange.Extension` the release runs.",
    examples: ["extension MyApp.Extension"],
    target: Extension,
    args: [:module],
    schema: [
      module: [type: :atom, required: true],
      options: [
        type: :keyword_list,
        default: [],
        doc: "What the extension's `children/1` receives."
      ]
    ]
  }

  @extensions %Spark.Dsl.Section{
    name: :extensions,
    describe:
      "The extensions the release runs, in start order. Without the section, the platform's default set; an empty one runs the kernel only.",
    examples: [
      """
      extensions do
        extension MyApp.Extension
      end
      """
    ],
    schema: [
      leaves_out: [
        type: {:list, :atom},
        default: [],
        doc:
          "Default extensions the product leaves out on purpose; the boot does not warn about them."
      ]
    ],
    entities: [@extension]
  }

  @departure %Spark.Dsl.Entity{
    name: :departure,
    describe: "A departure from the standard shape, and why it stays.",
    examples: ["departure :repo, \"Pool sized by the host\""],
    target: Departure,
    args: [:subject, :reason],
    schema: [
      subject: [
        type: :atom,
        required: true,
        doc:
          "`:product_module`, `:contexts`, `:agent_doc`, `:repo`, or an `Application` child's module, written as the child list writes it."
      ],
      reason: [type: :string, required: true, doc: "Why the product keeps it."]
    ]
  }

  @departures %Spark.Dsl.Section{
    name: :departures,
    describe:
      "The places the product departs from the standard shape on purpose; `Lagrange.Product.Wiring.findings/1` does not report them.",
    examples: [
      """
      departures do
        departure :repo, "Pool sized by the host"
      end
      """
    ],
    entities: [@departure]
  }

  @locale %Spark.Dsl.Entity{
    name: :locale,
    describe: "A language the product is read in, besides English.",
    examples: ["locale :zh, name: \"中文\", english: \"Chinese\""],
    target: Locale,
    args: [:code],
    schema: [
      code: [type: :atom, required: true, doc: "The language's code, as `:zh`."],
      name: [type: :string, required: true, doc: "Its name in itself, which the picker shows."],
      english: [type: :string, required: true, doc: "Its name in English, which a model is told."]
    ]
  }

  @locales %Spark.Dsl.Section{
    name: :locales,
    describe: "The languages besides English, in the order the picker lists them.",
    examples: [
      """
      locales do
        locale :zh, name: "中文", english: "Chinese"
      end
      """
    ],
    entities: [@locale]
  }

  use Spark.Dsl.Extension,
    sections: [
      @names,
      @identity,
      @sign_in,
      @engine,
      @tenancy,
      @billing,
      @notifications,
      @guidance,
      @meters,
      @inbound,
      @integrations,
      @capabilities,
      @extensions,
      @departures,
      @locales
    ],
    transformers: [Transformers.DefaultChannels, Transformers.Check],
    verifiers: [Verifiers.Modules, Verifiers.Extensions, Verifiers.Integrations]

  @doc false
  def weight(weight) when is_number(weight) and weight > 0 and weight <= 1, do: {:ok, weight}

  def weight(other),
    do: {:error, "expected a number in (0, 1] for cache_read_weight, got: #{inspect(other)}"}
end
