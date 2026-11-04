defmodule Lagrange.ModelAccess.Backend do
  @moduledoc """
  Every way out to a model provider, its guarantee declaration and its
  availability (`model-access/015-FR-001`, `015-FR-002`, `FR-052`, ADR 0011).

  Two agent kinds run an invocation: `:delegated_cli`, where the harness
  runs the tool loop, and `:api`, where the platform runs it over the
  provider's messages API. `:openai_compatible` is the same platform loop on
  the OpenAI-compatible adapter (`model-access/FR-065`), recorded as `:api`.
  The application gateway and image generation are rows of the same table:
  each makes one generation call with no loop.

  Each row states where its loop runs (`loop/1`): `:harness`, `:platform`
  or `:none`. Each names the backend its consumption records carry
  (`recorded_as/1`). `guarantee/2` is total over `rows/0` x `guarantees/0`,
  so a guarantee can only be declared `:not_provided`, never omitted.

  Availability is reported before capacity is spent: `available/1` and
  `unavailable/3` return an `Availability`, a provider's mid-run refusal a
  `Refusal`.
  """
  @moduledoc tier: :public

  alias Lagrange.ModelAccess.Cli.Env
  alias Lagrange.ModelAccess.Cli.Provenance

  defmodule Availability do
    @moduledoc """
    A backend's availability, reported before capacity is consumed.

    `reason` is `nil` exactly when `available?` is true.
    """
    @moduledoc tier: :internal

    @type reason :: :absent | :unauthenticated | :unsupported_version

    @type t :: %__MODULE__{
            backend: atom(),
            available?: boolean(),
            reason: reason() | nil,
            detail: String.t() | nil
          }

    @enforce_keys [:backend, :available?]
    defstruct [:backend, :available?, :reason, :detail]
  end

  defmodule Refusal do
    @moduledoc """
    A provider-side refusal, held apart from a failure of the work.

    Separate from `Availability`: availability is decided before capacity is
    spent, a refusal happens mid-run, and only a refusal is retriable.
    `retriable?` is on the struct so callers cannot re-derive it wrongly.
    """
    @moduledoc tier: :internal

    @type reason :: :rate_limit | :quota | :outage | :authentication

    @type t :: %__MODULE__{
            reason: reason(),
            detail: String.t(),
            retriable?: boolean(),
            retry_after_ms: non_neg_integer() | nil
          }

    @enforce_keys [:reason, :detail, :retriable?]
    defstruct [:reason, :detail, :retry_after_ms, retriable?: true]
  end

  @typedoc "The agent backend kinds: who runs an invocation's tool loop."
  @type kind :: :delegated_cli | :api

  @typedoc "A row of the guarantee table: an agent kind or a single-call way out."
  @type row :: kind() | :openai_compatible | :app_gateway | :image_generation

  @typedoc "Where a row's loop runs."
  @type loop :: :harness | :platform | :none

  @typedoc """
  What a backend promises for one guarantee. `:self_reported` is a figure the
  harness reports about itself, which the platform did not observe.
  """
  @type level :: :provided | :self_reported | :not_provided

  @type guarantee :: %{level: level(), note: String.t()}

  @typedoc """
  The outcomes a backend execution can reach. `:cancelled` (exit 143) is a
  deliberate teardown, not a failure.
  """
  @type outcome :: :failed | :crashed | :unresponsive | :cancelled

  @kinds [:delegated_cli, :api]

  @rows %{
    delegated_cli: %{loop: :harness, recorded_as: :delegated_cli, provider: :anthropic},
    api: %{loop: :platform, recorded_as: :api, provider: :anthropic},
    openai_compatible: %{loop: :platform, recorded_as: :api, provider: :openai_compatible},
    app_gateway: %{loop: :none, recorded_as: :api, provider: :anthropic},
    image_generation: %{loop: :none, recorded_as: :platform_tool, provider: :gemini}
  }

  @row_names [:delegated_cli, :api, :openai_compatible, :app_gateway, :image_generation]

  # The four rows below `:provided` on `:delegated_cli` (per_call_tracing,
  # consumption_measurement, cost_basis, prompt_version) are what its opaque
  # loop cannot give; `:api` provides all four.
  @guarantee_table %{
    run_ownership: %{
      delegated_cli:
        {:provided,
         "non-negotiable (FR-004): the harness executes work within a run, " <>
           "it never owns the run"},
      api: {:provided, "the platform's loop executes work within a run and never owns the run"},
      openai_compatible:
        {:provided, "the platform's loop executes work within a run and never owns the run"},
      app_gateway: {:provided, "one call within an application's request; it owns no run"},
      image_generation:
        {:provided, "one call the platform makes within a run or a request; it owns no run"}
    },
    per_call_tracing: %{
      delegated_cli:
        {:not_provided,
         "the harness runs an opaque loop; individual model calls are not observable, " <>
           "so 010-FR-003 is recorded as unmet rather than assumed (FR-014)"},
      api: {:provided, "the platform makes every model call and records each (FR-050)"},
      openai_compatible: {:provided, "the platform makes every model call and records each"},
      app_gateway: {:provided, "each call is one request and one record"},
      image_generation: {:provided, "each generation is one request and one record"}
    },
    consumption_measurement: %{
      delegated_cli:
        {:self_reported, "the harness reports its own totals; the platform did not observe them"},
      api: {:provided, "read from the provider's usage report on each call the platform made"},
      openai_compatible:
        {:provided, "read from the endpoint's `prompt_tokens` and `completion_tokens`"},
      app_gateway:
        {:self_reported, "the provider's usage figures as the gateway reads them from the stream"},
      image_generation: {:provided, "the provider's token counts on the reply the platform read"}
    },
    cost_basis: %{
      delegated_cli:
        {:self_reported, "`total_cost_usd` is the harness's own client-side estimate"},
      api: {:provided, "priced by the platform from the catalog's per-token prices"},
      openai_compatible:
        {:not_provided, "the catalog does not price the adapter's model; tokens are recorded"},
      app_gateway:
        {:not_provided, "tokens are recorded against the application's cap, not priced"},
      image_generation:
        {:provided, "priced by the platform from the image model's prices and markup"}
    },
    model_identity: %{
      delegated_cli: {:provided, "carried by the `system/init` and `result` events"},
      api: {:provided, "the platform names the model on every request"},
      openai_compatible: {:provided, "the deployment names the model the endpoint serves"},
      app_gateway: {:provided, "the gateway names the model from its menu"},
      image_generation: {:provided, "the image model is named on every request"}
    },
    prompt_version: %{
      delegated_cli:
        {:not_provided, "not applicable -- the harness owns its own prompts (FR-014)"},
      api: {:provided, "the platform sends the system prompt and records its digest"},
      openai_compatible:
        {:provided, "the platform sends the system prompt and records its digest"},
      app_gateway: {:not_provided, "the application owns its prompts"},
      image_generation: {:not_provided, "the caller's prompt is sent as written"}
    },
    cancellation: %{
      delegated_cli: {:provided, "SIGTERM then tree teardown; exit 143 is a cancellation"},
      api: {:provided, "the loop stops between calls and kills a running tool's process"},
      openai_compatible: {:provided, "the loop stops between calls"},
      app_gateway: {:not_provided, "a call runs to the provider's last event"},
      image_generation: {:not_provided, "a generation runs to the provider's reply"}
    },
    cost_cap: %{
      delegated_cli: {:provided, "platform-enforced, and also bounded upstream by a budget flag"},
      api: {:provided, "platform-enforced: the loop stops when the run's budget is spent"},
      openai_compatible:
        {:not_provided, "an unpriced call spends nothing a run's budget can count"},
      app_gateway: {:provided, "the application's monthly cap is held before the call"},
      image_generation: {:not_provided, "nothing caps one generation's cost before it is made"}
    }
  }

  @guarantee_names @guarantee_table |> Map.keys() |> Enum.sort()

  @doc "The agent backend kinds."
  @spec kinds() :: [kind()]
  def kinds, do: @kinds

  @doc """
  Every row of the guarantee table: the agent kinds, the single-call rows,
  then one `:media_<id>` row per routed media provider (`model-access/FR-045`).
  """
  @spec rows() :: [row() | atom()]
  def rows, do: @row_names ++ Map.keys(media_rows())

  @doc "Every guarantee the table declares."
  @spec guarantees() :: [atom()]
  def guarantees, do: @guarantee_names

  @doc "Where `row`'s loop runs."
  @spec loop(row()) :: loop()
  def loop(row), do: row!(row).loop

  @doc "The backend `row`'s consumption records name."
  @spec recorded_as(row()) :: atom()
  def recorded_as(row), do: row!(row).recorded_as

  @doc """
  What `row` promises for `guarantee`.

  Total over `rows/0` x `guarantees/0`, so an absent entry cannot be confused
  with `:not_provided`.
  """
  @spec guarantee(row(), atom()) :: guarantee() | nil
  def guarantee(row, guarantee) when row in @row_names do
    with %{} = levels <- Map.get(@guarantee_table, guarantee),
         {level, note} <- Map.get(levels, row) do
      %{level: level, note: note}
    else
      _ -> nil
    end
  end

  def guarantee(row, guarantee) when is_atom(row) do
    %{module: provider} = row!(row)

    if guarantee in @guarantee_names do
      {level, note} =
        Map.get_lazy(provider.guarantees(), guarantee, fn -> media_default(guarantee) end)

      %{level: level, note: note}
    end
  end

  defp media_default(:run_ownership),
    do: {:provided, "one job the platform submits within a run or a request; it owns no run"}

  defp media_default(:model_identity), do: {:provided, "the provider is named on every job"}

  defp media_default(:prompt_version),
    do: {:not_provided, "the caller's prompt is sent as written"}

  defp media_default(:cancellation),
    do: {:provided, "the gateway asks the provider to cancel the job"}

  defp media_default(:cost_cap),
    do: {:provided, "the run reserves the job's estimate before it is submitted"}

  defp media_default(_guarantee), do: {:not_provided, "the provider declares nothing for it"}

  defp media_rows do
    for provider <- Lagrange.ModelAccess.Media.providers(),
        row = Lagrange.ModelAccess.Media.backend(provider),
        row not in @row_names,
        into: %{},
        do:
          {row,
           %{
             loop: :none,
             recorded_as: :platform_tool,
             provider: String.to_atom(provider.id()),
             module: provider
           }}
  end

  defp row!(row) when row in @row_names, do: @rows[row]

  defp row!(row) do
    case Map.fetch(media_rows(), row) do
      {:ok, media_row} -> media_row
      :error -> raise FunctionClauseError, module: __MODULE__, function: :row!, arity: 1
    end
  end

  @doc """
  Every guarantee `row` does not fully provide, for recording onto a run so
  the gap is explicit rather than an absence.
  """
  @spec unmet(row()) :: [{atom(), guarantee()}]
  def unmet(row) do
    row!(row)

    guarantees()
    |> Enum.map(&{&1, guarantee(row, &1)})
    |> Enum.reject(fn {_name, %{level: level}} -> level == :provided end)
  end

  @doc "Reports `backend` as available."
  @spec available(atom()) :: Availability.t()
  def available(backend) when is_atom(backend) do
    %Availability{backend: backend, available?: true}
  end

  @doc """
  Reports `backend` as unavailable, by name and with a detail.

  The three reasons stay distinct because each calls for a different action:
  install, supply a credential, or upgrade. `detail` must be non-empty: it
  names the instance an operator acts on.
  """
  @spec unavailable(atom(), Availability.reason(), String.t()) :: Availability.t()
  def unavailable(backend, reason, detail)
      when is_atom(backend) and
             reason in [:absent, :unauthenticated, :unsupported_version] and
             is_binary(detail) and detail != "" do
    %Availability{backend: backend, available?: false, reason: reason, detail: detail}
  end

  @refusal_reasons [:rate_limit, :quota, :outage, :authentication]

  @doc """
  Every provider-side refusal reason.

  All are retriable; a non-retriable reason belongs on the work-failure path,
  where it is recorded as a defect.
  """
  @spec refusal_reasons() :: [Refusal.reason()]
  def refusal_reasons, do: @refusal_reasons

  @doc """
  Builds a refusal report. `detail` must be non-empty, as in `unavailable/3`.
  """
  @spec refusal(Refusal.reason(), String.t(), keyword()) :: Refusal.t()
  def refusal(reason, detail, opts \\ [])

  def refusal(reason, detail, opts)
      when reason in @refusal_reasons and is_binary(detail) and detail != "" do
    %Refusal{
      reason: reason,
      detail: detail,
      retriable?: true,
      retry_after_ms: Keyword.get(opts, :retry_after_ms)
    }
  end

  @doc """
  Whether `term` is a provider refusal rather than a failure of the work.

  An execution `outcome/0` is never a refusal: treating a `:failed` process as
  one would mark failing runs retriable and never record a defect.
  """
  @spec refusal?(term()) :: boolean()
  def refusal?(%Refusal{}), do: true
  def refusal?({:refused, %Refusal{}}), do: true
  def refusal?(_term), do: false

  @doc """
  Classifies an HTTP status as a provider refusal, or not.

  The statuses come from the harness:
  `Lagrange.ModelAccess.Cli.Events.classify_result/1` scrapes them from the CLI's
  error text. The four reasons stay distinct because each needs a different
  remedy: wait, top up, or replace a credential.

  400, 404 and 422 are not refusals: they are a defect in our request, and
  retrying it unchanged would loop forever.
  """
  @spec classify_status(integer()) :: {:refused, Refusal.t()} | :not_a_refusal
  def classify_status(429),
    do: {:refused, refusal(:rate_limit, "the provider rate-limited this request (HTTP 429)")}

  def classify_status(401),
    do: {:refused, refusal(:authentication, "the provider rejected the credential (HTTP 401)")}

  # 403 is `quota`: it usually means an exhausted balance, not a bad credential.
  def classify_status(403),
    do:
      {:refused,
       refusal(:quota, "the provider refused for permissions or exhausted quota (HTTP 403)")}

  def classify_status(status) when is_integer(status) and status >= 500 and status < 600,
    do: {:refused, refusal(:outage, "the provider returned a server error (HTTP #{status})")}

  def classify_status(status) when is_integer(status), do: :not_a_refusal

  @doc "The kind a tier that binds none runs on."
  @spec kind() :: kind()
  def kind, do: :delegated_cli

  @doc """
  Whether the CLI is installed on this host, reported before any capacity is
  consumed.

  Only `:absent` is decided here. Whether a particular invocation can
  authenticate is `invocation_availability/1`.
  """
  def availability do
    cmd = Provenance.command()

    case System.find_executable(cmd) do
      nil ->
        unavailable(
          Lagrange.ModelAccess.Cli,
          :absent,
          "#{cmd} was not found on PATH; the delegated-CLI backend cannot execute"
        )

      _path ->
        available(Lagrange.ModelAccess.Cli)
    end
  end

  @doc """
  Whether one invocation can execute, from its own options.

  `opts` is the keyword list `Lagrange.ModelAccess.Cli.invoke/3` was given, after
  `merge_credentials/2`, so `:env` is everything the child will be handed.

  Nothing is launched or probed, so no capacity is spent. The child runs under
  an empty `HOME` with the login keychain denied, so `:env` is its only
  credential channel. Without one the run could only fail as
  `:not_authenticated`; this reports that before launch.

  `:unauthenticated` is only decided for `Provenance.default_command/0`: a
  differently configured executable may authenticate some other way.
  `:absent` is not re-checked; the launch names a missing binary itself.
  `Cli.invoke/3` asks this after claiming the run's agent home, so a home held
  by a live run is not misreported as missing credentials.
  """
  @spec invocation_availability(keyword()) :: Availability.t()
  def invocation_availability(opts) when is_list(opts) do
    cmd = Provenance.command()
    credentials = Keyword.get(opts, :env, [])

    if cmd == Provenance.default_command() and not Env.credential_supplied?(credentials) do
      unavailable(
        Lagrange.ModelAccess.Cli,
        :unauthenticated,
        "#{cmd} was handed no credential for this invocation and can reach none of " <>
          "its own: it runs under an empty HOME with the login keychain denied. " <>
          "Supply one of #{Enum.join(Env.credential_env_names(), " or ")} as `:env`"
      )
    else
      available(Lagrange.ModelAccess.Cli)
    end
  end
end
