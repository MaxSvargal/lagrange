defmodule Lagrange.Verification.Runtime do
  @moduledoc """
  The one path every `ensures`, `invariant`, action and step `requires`
  takes (`verification/FR-004`, `verification/FR-005`). The mode is read on
  every call: `config :lagrange_resource, Lagrange.Verification.Runtime,
  mode:` when set (`:production` reads the production mode); else `:assert`
  where the package is compiled for dev or test; else the production mode,
  `production:` of the same config (default `:record`) or its
  `overrides: %{subject => mode}`. `:assert` raises
  `Lagrange.Verification.Violated`; `:record` emits
  `[:lagrange, :verification, :violated]` and hands the violation to the
  configured recorder, and the caller's work goes on; `:refuse` records too
  and returns `{:error, Lagrange.Verification.Refused}` to a caller that
  passed `refusable: true`, which rolls its action back.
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

  @asserting Mix.env() in [:dev, :test]

  @doc "The mode for `subject`, read at call time."
  @spec mode(String.t() | nil) :: :assert | :record | :refuse
  def mode(subject \\ nil) do
    case Keyword.get(config(), :mode) do
      nil -> if @asserting, do: :assert, else: production(subject)
      :production -> production(subject)
      mode -> mode
    end
  end

  defp production(subject) do
    settings = config()

    Map.get(
      Keyword.get(settings, :overrides, %{}),
      subject,
      Keyword.get(settings, :production, :record)
    )
  end

  @doc """
  Checks that `held?` is true for `subject`'s `check`, named by `function`.
  `meta` may carry `tenant_id`, `run_id`, `detail`, `caller` (named by the
  raised violation), and `defer`: a
  one-argument function handed the violation instead of the recorder, for a
  caller that records once its transaction is over; and `refusable: true`
  from a caller that can roll its action back. Returns `:ok`, raises in
  `:assert` mode, and returns `{:error, refused}` in `:refuse` mode to a
  refusable caller.
  """
  @spec check(String.t(), check(), String.t(), boolean(), map()) :: :ok | {:error, Exception.t()}
  def check(_subject, _check, _function, true, _meta), do: :ok

  def check(subject, check, function, _held?, meta) do
    case mode(subject) do
      :assert ->
        raise Violated, subject: subject, check: check, function: function, caller: meta[:caller]

      mode ->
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

        refused(mode, meta, subject: subject, check: check, function: function)
    end
  end

  defp refused(:refuse, %{refusable: true}, fields) do
    blame = if fields[:check] == :requires, do: :caller, else: :action
    {:error, Lagrange.Verification.Refused.exception([blame: blame] ++ fields)}
  end

  defp refused(_mode, _meta, _fields), do: :ok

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
