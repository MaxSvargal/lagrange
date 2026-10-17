defmodule Axonn.ModelAccess.Backend do
  @moduledoc """
  The execution backend's facts and its guarantee declaration.

  Every interaction runs through a named backend; unavailability is reported
  by name before capacity is consumed; and a guarantee a backend does not
  provide is an explicit, recorded property.

  There is one backend kind, the delegated CLI, because calling an LLM over an
  HTTP API is banned. A requirement for a second, direct-API kind is
  superseded by that ban, not satisfied.

  The ban governs the agents' execution backend. A supplier of image bytes
  (`Axonn.ModelAccess.Images`, `model-access/FR-036`) is a platform tool the
  platform calls on an agent's behalf, like a stock library: it runs no agent,
  holds no conversation and is never a backend kind of an invocation.

  The guarantee table is data so it can be read at runtime and written onto a
  run. `guarantee/2` is total, so a guarantee can only be declared
  `:not_provided`, never omitted.

  Availability is not an execution error: it must be reported before capacity
  is spent. `available/1` and `unavailable/3` return an `Availability` struct,
  mirroring `ExSandbox.Capability`'s `{name, available?, detail}` shape.
  """

  alias Axonn.ModelAccess.Cli.Env
  alias Axonn.ModelAccess.Cli.Provenance

  defmodule Availability do
    @moduledoc """
    A backend's availability, reported before capacity is consumed.

    `reason` is `nil` exactly when `available?` is true.
    """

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

  @typedoc """
  The backend kinds this platform has. One, by policy: all model access goes
  through the local Claude Code CLI.
  """
  @type kind :: :delegated_cli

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

  @kinds [:delegated_cli]

  # Four rows are below `:provided` for the only backend, so `unmet/1` reports
  # them on every run by design: per_call_tracing, consumption_measurement,
  # cost_basis, prompt_version.
  @guarantee_table %{
    run_ownership: %{
      delegated_cli:
        {:provided,
         "non-negotiable (FR-004): the harness executes work within a run, " <>
           "it never owns the run"}
    },
    per_call_tracing: %{
      delegated_cli:
        {:not_provided,
         "the harness runs an opaque loop; individual model calls are not observable, " <>
           "so 010-FR-003 is recorded as unmet rather than assumed (FR-014)"}
    },
    consumption_measurement: %{
      delegated_cli:
        {:self_reported, "the harness reports its own totals; the platform did not observe them"}
    },
    cost_basis: %{
      delegated_cli:
        {:self_reported, "`total_cost_usd` is the harness's own client-side estimate"}
    },
    model_identity: %{
      delegated_cli: {:provided, "carried by the `system/init` and `result` events"}
    },
    prompt_version: %{
      delegated_cli:
        {:not_provided, "not applicable -- the harness owns its own prompts (FR-014)"}
    },
    cancellation: %{
      delegated_cli: {:provided, "SIGTERM then tree teardown; exit 143 is a cancellation"}
    },
    cost_cap: %{
      delegated_cli: {:provided, "platform-enforced, and also bounded upstream by a budget flag"}
    }
  }

  @guarantee_names @guarantee_table |> Map.keys() |> Enum.sort()

  @doc "Every backend kind this platform knows."
  @spec kinds() :: [kind()]
  def kinds, do: @kinds

  @doc "Every guarantee the table declares."
  @spec guarantees() :: [atom()]
  def guarantees, do: @guarantee_names

  @doc """
  What `kind` promises for `guarantee`.

  Total over `kinds/0` x `guarantees/0`, so an absent entry cannot be confused
  with `:not_provided`.
  """
  @spec guarantee(kind(), atom()) :: guarantee() | nil
  def guarantee(kind, guarantee) when kind in @kinds do
    with %{} = row <- Map.get(@guarantee_table, guarantee),
         {level, note} <- Map.get(row, kind) do
      %{level: level, note: note}
    else
      _ -> nil
    end
  end

  @doc """
  Every guarantee a `kind` does not fully provide, for recording onto a run so
  the gap is explicit rather than an absence.
  """
  @spec unmet(kind()) :: [{atom(), guarantee()}]
  def unmet(kind) when kind in @kinds do
    guarantees()
    |> Enum.map(&{&1, guarantee(kind, &1)})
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
  `Axonn.ModelAccess.Cli.Events.classify_result/1` scrapes them from the CLI's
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

  @doc "The one backend's kind, recorded per interaction."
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
          Axonn.ModelAccess.Cli,
          :absent,
          "#{cmd} was not found on PATH; the delegated-CLI backend cannot execute"
        )

      _path ->
        available(Axonn.ModelAccess.Cli)
    end
  end

  @doc """
  Whether one invocation can execute, from its own options.

  `opts` is the keyword list `Axonn.ModelAccess.Cli.invoke/3` was given, after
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
        Axonn.ModelAccess.Cli,
        :unauthenticated,
        "#{cmd} was handed no credential for this invocation and can reach none of " <>
          "its own: it runs under an empty HOME with the login keychain denied. " <>
          "Supply one of #{Enum.join(Env.credential_env_names(), " or ")} as `:env`"
      )
    else
      available(Axonn.ModelAccess.Cli)
    end
  end
end
