defmodule Lagrange.Engine.Harness do
  @moduledoc """
  The engine's per-invocation port to a model harness (`engine/FR-441`):
  start an invocation, decode and read its lines, the version it runs, the
  platform tools a grant allows and its egress confinement.

  The implementation is `config :lagrange_engine, Lagrange.Engine, harness: module`. The
  values that cross are `Lagrange.Engine.Harness.Spec`,
  `Lagrange.Engine.Harness.Event` and plain data; a credential never does.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Harness.Event
  alias Lagrange.Engine.Harness.Spec

  @type grant_scope :: :variant | :run
  @type grant :: map()

  @callback start(Spec.t()) :: {:ok, Enumerable.t()} | {:error, term()}
  @callback driver() :: module() | nil
  @callback offline_driver() :: module()
  @callback invoke_metered(
              module() | nil,
              String.t() | [map()],
              map() | (-> term()),
              keyword(),
              map()
            ) ::
              term()
  @callback put_stage(keyword(), keyword()) :: keyword()
  @callback confine_egress(keyword()) :: {:ok, keyword()} | :unavailable
  @callback escalation_ms() :: non_neg_integer()
  @callback interrupt(pid()) :: :ok
  @callback flush_interrupts() :: :ok
  @callback tenant_funded?(String.t()) :: boolean()

  @callback command() :: String.t()
  @callback commands() :: [String.t()]
  @callback version() :: String.t() | :unknown
  @callback version_floor() :: String.t()
  @callback meets_version_floor?() :: boolean()
  @callback reported_version(map()) :: String.t() | :unknown
  @callback executable_evidence() :: map()

  @callback grant_ceilings(grant_scope()) :: %{String.t() => pos_integer()}
  @callback grants_held() :: [grant()]
  @callback grant(tuple()) :: String.t() | nil
  @callback allow(String.t() | nil, [String.t()], term()) :: :ok
  @callback allows?(grant(), String.t()) :: boolean()
  @callback revoke(String.t() | nil) :: :ok
  @callback revoke_run(String.t()) :: :ok
  @callback lookup(String.t()) :: {:ok, grant()} | :error
  @callback spend(String.t(), String.t()) ::
              :ok | {:over, pos_integer(), %{String.t() => pos_integer()}}

  @callback decode(binary()) :: {:ok, map()} | {:error, :unparseable}
  @callback event(map()) :: Event.t()
  @callback fold(Enumerable.t()) :: [Event.t()]
  @callback result_line?(map()) :: boolean()
  @callback classify_result(map()) :: {term(), map() | nil}
  @callback lifecycle(map()) :: [{:harness_event, String.t(), map()}]
  @callback block_deltas(map()) :: list()
  @callback blocks() :: [String.t()]
  @callback tool_label(binary()) :: binary() | nil
  @callback tool_events(map()) :: list()
  @callback spawning_tools() :: [String.t()]
  @callback sub_agent_turns(map()) :: [{binary(), binary(), binary()}]

  defp call(callback, args), do: Lagrange.Engine.Binding.call(:harness, callback, args)

  def start(%Spec{} = spec), do: call(:start, [spec])
  def driver, do: call(:driver, [])
  def offline_driver, do: call(:offline_driver, [])

  def invoke_metered(driver, prompt, invocation, opts, attribution),
    do: call(:invoke_metered, [driver, prompt, invocation, opts, attribution])

  def put_stage(opts, stage), do: call(:put_stage, [opts, stage])
  def confine_egress(opts), do: call(:confine_egress, [opts])
  def escalation_ms, do: call(:escalation_ms, [])
  def interrupt(pid), do: call(:interrupt, [pid])
  def flush_interrupts, do: call(:flush_interrupts, [])
  def tenant_funded?(tenant_ref), do: call(:tenant_funded?, [tenant_ref])

  def command, do: call(:command, [])
  def commands, do: call(:commands, [])
  def version, do: call(:version, [])
  def version_floor, do: call(:version_floor, [])
  def meets_version_floor?, do: call(:meets_version_floor?, [])
  def reported_version(init), do: call(:reported_version, [init])
  def executable_evidence, do: call(:executable_evidence, [])

  def grant_ceilings(scope), do: call(:grant_ceilings, [scope])
  def grants_held, do: call(:grants_held, [])
  def grant(scope), do: call(:grant, [scope])
  def allow(token, names, profiles), do: call(:allow, [token, names, profiles])
  def allows?(grant, tool), do: call(:allows?, [grant, tool])
  def revoke(token), do: call(:revoke, [token])
  def revoke_run(run_id), do: call(:revoke_run, [run_id])
  def lookup(token), do: call(:lookup, [token])
  def spend(token, tool), do: call(:spend, [token, tool])

  def decode(line), do: call(:decode, [line])
  def event(raw), do: call(:event, [raw])
  def fold(lines), do: call(:fold, [lines])
  def result_line?(raw), do: call(:result_line?, [raw])
  def classify_result(raw), do: call(:classify_result, [raw])
  def lifecycle(raw), do: call(:lifecycle, [raw])
  def block_deltas(raw), do: call(:block_deltas, [raw])
  def blocks, do: call(:blocks, [])
  def tool_label(line), do: call(:tool_label, [line])
  def tool_events(raw), do: call(:tool_events, [raw])
  def spawning_tools, do: call(:spawning_tools, [])
  def sub_agent_turns(raw), do: call(:sub_agent_turns, [raw])
end
