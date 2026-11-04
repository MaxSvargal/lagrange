defmodule LagrangeAdminWeb.StepUp do
  @moduledoc """
  The admin half of the step-up. The guard is
  `Lagrange.Operators.Checks.RecentSecondFactor`, which forbids a sensitive
  action without a `stepped_up_at` from the last 10 minutes; this module lets
  the page ask for a code first instead of failing the write.

  The session keeps `"stepped_up_at"` (unix seconds), restored by `restore/2`.
  The LiveView cannot write the cookie, so it hands the browser a short-lived
  `token/1`, which `POST /session/step-up` trades for the session key.
  """
  @moduledoc tier: :public

  alias Lagrange.Operators.Operator

  @key "stepped_up_at"
  @window_seconds 10 * 60
  @salt "admin step-up"

  @doc "The session key the step-up time lives under."
  def session_key, do: @key

  @doc "Puts the session's step-up time on `operator`, when it is still fresh."
  @spec restore(Operator.t(), map()) :: Operator.t()
  def restore(%Operator{} = operator, session) do
    with at when is_integer(at) <- session[@key],
         {:ok, at} <- DateTime.from_unix(at),
         true <- within_window?(at) do
      Ash.Resource.put_metadata(operator, :stepped_up_at, at)
    else
      _stale_or_missing -> operator
    end
  end

  @doc "True when `operator` confirmed a code in the last 10 minutes."
  @spec fresh?(term()) :: boolean()
  def fresh?(%Operator{__metadata__: %{stepped_up_at: %DateTime{} = at}}), do: within_window?(at)
  def fresh?(_actor), do: false

  defp within_window?(at) do
    age = DateTime.diff(DateTime.utc_now(), at, :second)
    age >= 0 and age <= @window_seconds
  end

  @doc """
  True when the item action `action` (as Backpex holds it, `%{module: ...}`)
  on `live_resource` runs a sensitive Ash action (the module's `ash_action/0`,
  else the key), or the module declares `sensitive?/0`.
  """
  @spec sensitive?(module(), {atom(), map()}) :: boolean()
  def sensitive?(live_resource, {key, %{module: module}}) do
    resource = live_resource.adapter_config(:resource)
    Code.ensure_loaded(module)
    ash_action = if function_exported?(module, :ash_action, 0), do: module.ash_action(), else: key

    (function_exported?(module, :sensitive?, 0) and module.sensitive?()) or
      (Lagrange.Resource.OperatorAccess in Spark.extensions(resource) and
         ash_action in Spark.Dsl.Extension.get_opt(
           resource,
           [:operator_access],
           :sensitive_actions,
           []
         ))
  end

  def sensitive?(_live_resource, _action), do: false

  @doc """
  `assigns` with the operator treated as stepped up this moment, to ask
  whether a policy would allow an action once the operator confirms a code.
  Only for deciding what to offer: a write runs as the operator really is.
  """
  @spec assume_fresh(map()) :: map()
  def assume_fresh(%{current_user: %Operator{} = operator} = assigns),
    do: %{
      assigns
      | current_user: Ash.Resource.put_metadata(operator, :stepped_up_at, DateTime.utc_now())
    }

  def assume_fresh(assigns), do: assigns

  @doc "A token, valid for a minute, that lets the browser store `operator`'s step-up."
  @spec token(Operator.t()) :: String.t()
  def token(%Operator{id: id, __metadata__: %{stepped_up_at: %DateTime{} = at}}),
    do: Phoenix.Token.sign(LagrangeAdminWeb.endpoint(), @salt, {id, DateTime.to_unix(at)})

  @doc "The step-up time `token` carries for `operator`, or `:error`."
  @spec verify(Operator.t(), String.t()) :: {:ok, integer()} | :error
  def verify(%Operator{id: id}, token) when is_binary(token) do
    case Phoenix.Token.verify(LagrangeAdminWeb.endpoint(), @salt, token, max_age: 60) do
      {:ok, {^id, at}} -> {:ok, at}
      _other -> :error
    end
  end

  def verify(_operator, _token), do: :error
end
