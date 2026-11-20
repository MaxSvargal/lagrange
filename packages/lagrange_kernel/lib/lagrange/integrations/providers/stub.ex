defmodule Lagrange.Integrations.Providers.Stub do
  @moduledoc """
  A provider for development and test (`platform/FR-289`): declare it with
  `stub?: true`. It posts each check and delivery, credentials in the form
  body, to the connection's `url` setting through
  `Lagrange.Integrations.Context.request/3`, so a test answers it with
  `Req.Test` and sees every call logged masked. A 2xx answer passes, with
  the body's `"id"` as the external id; a 401 or 403 is refused
  credentials, which need a person; a 5xx or an unreachable host may be
  retried; anything else is permanent.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Integrations.Provider

  alias Lagrange.Integrations.{Context, Failure, Receipt}

  @impl true
  def settings_schema,
    do: [
      url: [type: :string, default: "https://stub.lagrange.test"],
      login: [type: :string]
    ]

  @impl true
  def secret_fields, do: [:password]

  @impl true
  def check(ctx) do
    with {:ok, _body} <- call(ctx, :check, %{}), do: :ok
  end

  @impl true
  def deliver(ctx, message) do
    with {:ok, body} <- call(ctx, :deliver, Map.new(message, fn {k, v} -> {k, to_string(v)} end)) do
      {:ok, %Receipt{external_id: body_id(body), status: :accepted}}
    end
  end

  defp call(ctx, operation, params) do
    form =
      params
      |> Map.merge(%{login: ctx.settings[:login] || "", password: ctx.secrets[:password] || ""})
      |> Map.put(:reference, ctx.reference || "")

    case Context.request(ctx, operation,
           method: :post,
           url: "#{ctx.settings[:url]}/#{operation}",
           form: form
         ) do
      {:ok, %{body: body}} ->
        {:ok, body}

      {:error, %{kind: :unauthorized} = error} ->
        {:error, %Failure{reason: reason(error), permanent?: true, needs_person?: true}}

      {:error, %{kind: :unreachable} = error} ->
        {:error, %Failure{reason: reason(error)}}

      {:error, error} ->
        {:error, %Failure{reason: reason(error), permanent?: true}}
    end
  end

  defp reason(%{reason: %{"error" => message}}) when is_binary(message), do: message
  defp reason(%{reason: message}) when is_binary(message) and message != "", do: message
  defp reason(error), do: Lagrange.Http.describe(error)

  defp body_id(%{"id" => id}), do: to_string(id)
  defp body_id(_body), do: nil
end
