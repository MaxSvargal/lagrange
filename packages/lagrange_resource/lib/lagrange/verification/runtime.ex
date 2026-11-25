defmodule Lagrange.Verification.Runtime do
  @moduledoc """
  The one path every `ensures`, `invariant` and step `requires` takes
  (`verification/FR-004`, `verification/FR-005`). `config :lagrange_resource,
  Lagrange.Verification, mode:` is read on every call: `:assert` raises
  `Lagrange.Verification.Violated`; `:record` (the default) emits
  `[:lagrange, :verification, :violated]` and hands the violation to the
  configured recorder, and the caller's work goes on.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]

  require Logger

  alias Lagrange.Verification.Violated

  @event [:lagrange, :verification, :violated]

  @type check :: :ensures | :invariant | :requires

  @doc "The telemetry event a recorded violation emits."
  @spec event() :: [atom()]
  def event, do: @event

  @doc "The configured mode, read at call time."
  @spec mode() :: :assert | :record
  def mode, do: Keyword.get(config(), :mode, :record)

  @doc """
  Checks that `held?` is true for `subject`'s `check`, named by `function`.
  `meta` may carry `tenant_id`, `run_id`, `detail`, `caller` (named by the
  raised violation), and `defer`: a
  one-argument function handed the violation instead of the recorder, for a
  caller that records once its transaction is over. Returns `:ok`, or raises
  in `:assert` mode.
  """
  @spec check(String.t(), check(), String.t(), boolean(), map()) :: :ok
  def check(_subject, _check, _function, true, _meta), do: :ok

  def check(subject, check, function, _held?, meta) do
    case mode() do
      :assert ->
        raise Violated, subject: subject, check: check, function: function, caller: meta[:caller]

      _record ->
        violation = %{
          subject: subject,
          check: check,
          function: function,
          tenant_id: meta[:tenant_id],
          run_id: meta[:run_id],
          detail: meta[:detail] || %{}
        }

        :telemetry.execute(@event, %{count: 1}, Map.delete(violation, :detail))

        case meta[:defer] do
          defer when is_function(defer, 1) -> defer.(violation)
          _ -> record(violation)
        end

        :ok
    end
  end

  @doc "`\"Mod.fun/arity\"` for a `{Mod, :fun}` reference or a remote capture."
  @spec name({module(), atom()} | function(), non_neg_integer()) :: String.t()
  def name({module, fun}, arity), do: "#{inspect(module)}.#{fun}/#{arity}"

  def name(fun, _arity) when is_function(fun) do
    info = Function.info(fun)
    "#{inspect(info[:module])}.#{info[:name]}/#{info[:arity]}"
  end

  @doc """
  Calls a `{Mod, :fun}` reference or a capture with `args`; anything but
  `true` fails. A check that raises fails in `:record` mode and raises in
  `:assert` mode.
  """
  @spec holds?({module(), atom()} | function(), list()) :: boolean()
  def holds?(check, args) do
    call(check, args) == true
  rescue
    error ->
      if mode() == :assert, do: reraise(error, __STACKTRACE__)
      Logger.error("verification check raised: " <> Exception.message(error))
      false
  end

  defp call({module, fun}, args), do: apply(module, fun, args)
  defp call(fun, args) when is_function(fun), do: apply(fun, args)

  @doc "Hands `violation` to the configured recorder; a failing recorder is logged."
  @spec record(Lagrange.Verification.Recorder.violation()) :: :ok
  def record(violation) do
    recorder = Keyword.get(config(), :recorder, Lagrange.Verification.Recorder.Noop)
    recorder.record(violation)
    :ok
  rescue
    error ->
      Logger.error("verification recorder failed: " <> Exception.message(error))
      :ok
  catch
    kind, reason ->
      Logger.error("verification recorder failed: #{inspect({kind, reason})}")
      :ok
  end

  defp config, do: Lagrange.Config.get_env(:lagrange_resource, Lagrange.Verification.Runtime, [])
end
