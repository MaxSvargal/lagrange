defmodule AxonnPayments.Confirm do
  @moduledoc """
  Marks an order paid only once Stripe says its Checkout Session is paid.

  The session is always retrieved from Stripe, whatever a webhook event or a
  return URL claims, and the order is the session's `client_reference_id`.
  `mark_paid` is the application's: `(order_id, session) -> {:ok, order} |
  {:error, reason}`. An update refused because the order is no longer
  pending (Ash's `StaleRecord`) counts as paid, so the webhook and the
  return page confirming one order both succeed. An order the application
  does not have (Ash's `NotFound`, or `:not_found`) is `:ignored`: another
  application on the same Stripe account placed it.
  """

  require Logger

  alias AxonnPayments.Stripe

  @events ~w(checkout.session.completed checkout.session.async_payment_succeeded)

  @type mark_paid :: (String.t(), map() -> {:ok, term()} | :ok | {:error, term()})
  @type outcome :: {:ok, :paid | :unpaid | :ignored, map()} | {:error, term()}

  @doc "Confirms the Checkout Session `session_id`."
  @spec confirm(String.t(), mark_paid()) :: outcome()
  def confirm(session_id, mark_paid) when is_binary(session_id) do
    with {:ok, session} <- Stripe.retrieve_session(session_id) do
      case session do
        %{"payment_status" => "paid", "client_reference_id" => order_id}
        when is_binary(order_id) ->
          mark(order_id, session, mark_paid)

        _unpaid ->
          {:ok, :unpaid, session}
      end
    end
  end

  @doc """
  Confirms the session a verified webhook `event` names. Events the
  integration does not handle are `{:ok, :ignored}`.
  """
  @spec event(map(), mark_paid()) :: outcome() | {:ok, :ignored}
  def event(%{"type" => type, "data" => %{"object" => %{"id" => id}}}, mark_paid)
      when type in @events and is_binary(id),
      do: confirm(id, mark_paid)

  def event(_event, _mark_paid), do: {:ok, :ignored}

  @doc "The webhook event types the integration handles."
  @spec events() :: [String.t()]
  def events, do: @events

  defp mark(order_id, session, mark_paid) do
    case mark_paid.(order_id, session) do
      :ok -> {:ok, :paid, session}
      {:ok, _order} -> {:ok, :paid, session}
      {:error, reason} -> refused(reason, order_id, session)
    end
  end

  defp refused(reason, order_id, session) do
    cond do
      any?(reason, [Ash.Error.Changes.StaleRecord, :stale]) ->
        {:ok, :paid, session}

      any?(reason, [Ash.Error.Query.NotFound, :not_found]) ->
        Logger.info(
          "Stripe session #{session["id"]} names order #{inspect(order_id)}, " <>
            "which this application does not have; ignored"
        )

        {:ok, :ignored, session}

      true ->
        {:error, reason}
    end
  end

  defp any?(%{errors: errors}, kinds) when is_list(errors),
    do: Enum.any?(errors, &any?(&1, kinds))

  defp any?(%{__struct__: struct}, kinds), do: struct in kinds

  defp any?(reason, kinds) when is_atom(reason), do: reason in kinds
  defp any?(_other, _kinds), do: false
end
