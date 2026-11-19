defmodule Lagrange.Platform.TestSupport.Pager do
  @moduledoc "The fixture product's own direction `:pager` (`platform/FR-295`): `%{to:, text:}`."
  @behaviour Lagrange.Integrations.Direction

  @impl true
  def validate(%{to: to, text: text}) when is_binary(to) and is_binary(text), do: :ok
  def validate(_message), do: {:error, "a pager message is %{to: pager, text: text}"}
end

defmodule Lagrange.Platform.TestSupport.PagerGateway do
  @moduledoc """
  The fixture product's `:pager_gw` adapter (`platform/FR-295/S1`): only the
  callbacks the provider behaviour requires. It posts to the `url` setting
  with the token credential in the body and answers the gateway's `"id"`.
  """
  @behaviour Lagrange.Integrations.Provider

  alias Lagrange.Integrations.{Context, Failure, Receipt}

  @impl true
  def settings_schema,
    do: [url: [type: :string, default: "https://pager.example.test"], team: [type: :string]]

  @impl true
  def secret_fields, do: [:token]

  @impl true
  def check(ctx) do
    case post(ctx, :check, %{}) do
      {:ok, _response} -> :ok
      {:error, error} -> {:error, %Failure{reason: Lagrange.Http.describe(error)}}
    end
  end

  @impl true
  def deliver(ctx, %{to: to, text: text}) do
    case post(ctx, :page, %{to: to, text: text}) do
      {:ok, %{body: %{"id" => id}}} -> {:ok, %Receipt{external_id: id}}
      {:error, error} -> {:error, %Failure{reason: Lagrange.Http.describe(error)}}
    end
  end

  defp post(ctx, operation, params) do
    Context.request(ctx, operation,
      method: :post,
      url: "#{ctx.settings[:url]}/#{operation}",
      form: Map.merge(params, %{team: ctx.settings[:team], token: ctx.secrets[:token]})
    )
  end
end
