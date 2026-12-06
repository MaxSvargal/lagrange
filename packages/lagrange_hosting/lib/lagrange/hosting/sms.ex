defmodule Lagrange.Hosting.Sms do
  @moduledoc """
  The SMS stub an application posts its texts to (`platform/FR-344`): `POST
  SMS_URL` with `{to, text}` and the bearer `SMS_TOKEN`. The text is validated as
  the kernel's `:sms` direction validates it, then delivered through the
  organization's default `:sms` connection; with none, one outcome row reads
  `not_sent` and nothing leaves the platform.
  """
  @moduledoc tier: :public
  use Plug.Router

  alias Lagrange.Engine.Clock
  alias Lagrange.Hosting
  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Installation
  alias Lagrange.Integrations
  alias Lagrange.Integrations.Directions.Sms, as: Direction

  @item "sms"
  @prefix "sms_"
  @salt "sms application tokens"

  plug(:match)
  plug(:dispatch)

  post "/messages" do
    case resolve(bearer(conn)) do
      {:ok, app} -> send_text(conn, app, conn.body_params)
      :error -> json(conn, 401, %{error: "unknown_token"})
    end
  end

  match _ do
    send_resp(conn, 404, "")
  end

  @doc "`SMS_TOKEN`, and `SMS_URL` when the host knows its address, for a project with the item."
  @spec deliverables(String.t(), String.t() | nil) :: [%{name: String.t(), secret: String.t()}]
  def deliverables(project_ref, owner_ref) when is_binary(owner_ref) do
    case Hosting.list_installations(project_ref,
           query: [filter: [item: @item], limit: 1],
           actor: Actor.for_tenant_id(owner_ref)
         ) do
      {:ok, [installation]} ->
        [%{name: "SMS_TOKEN", secret: token(installation)}] ++ url()

      _none ->
        []
    end
  end

  def deliverables(_project_ref, _owner_ref), do: []

  defp url do
    case Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:url] do
      base when is_binary(base) and base != "" ->
        [%{name: "SMS_URL", secret: String.trim_trailing(base, "/") <> "/sms/v1/messages"}]

      _unset ->
        []
    end
  end

  defp send_text(conn, app, params) do
    message = %{to: text_of(params["to"]), text: text_of(params["text"])}

    case Direction.validate(message) do
      :ok ->
        conn |> deliver(app, message) |> respond()

      {:error, reason} ->
        json(conn, 422, %{error: reason})
    end
  end

  defp deliver(conn, app, message) do
    case Integrations.deliver(app.owner_ref, :sms, message) do
      {:ok, _receipt} ->
        record(app, :sent, nil)
        {conn, 202, %{status: "sent"}}

      {:error, reason} when reason in [:no_connection, :paused] ->
        record(app, :not_sent, "no SMS provider is connected")
        {conn, 202, %{status: "not_sent"}}

      {:error, failure} ->
        record(app, :failed, failure_reason(failure))
        {conn, 502, %{error: "unavailable"}}
    end
  end

  defp respond({conn, status, body}), do: json(conn, status, body)

  defp record(app, outcome, reason) do
    {:ok, _row} =
      Hosting.record_mail_outcome(
        %{
          project_ref: app.project_ref,
          channel: :sms,
          outcome: outcome,
          recipients: 1,
          reason: reason,
          at: Clock.now()
        },
        actor: Actor.platform()
      )
  end

  defp failure_reason(%{reason: reason}) when is_binary(reason), do: reason
  defp failure_reason(other), do: inspect(other)

  defp text_of(value) when is_binary(value), do: value
  defp text_of(_value), do: nil

  defp token(installation) do
    @prefix <>
      installation.owner_ref <> "." <> installation.id <> "." <> mac(installation)
  end

  defp resolve(@prefix <> rest) do
    with [owner_ref, id, given] <- String.split(rest, ".", parts: 3),
         {:ok, _owner} <- Ecto.UUID.cast(owner_ref),
         {:ok, _id} <- Ecto.UUID.cast(id),
         {:ok, %Installation{item: @item} = installation} <-
           Ash.get(Installation, id,
             actor: Actor.for_tenant_id(owner_ref),
             not_found_error?: false
           ),
         true <- Plug.Crypto.secure_compare(given, mac(installation)) do
      {:ok, %{project_ref: installation.project_ref, owner_ref: installation.owner_ref}}
    else
      _unknown -> :error
    end
  end

  defp resolve(_token), do: :error

  defp mac(installation) do
    :hmac
    |> :crypto.mac(:sha256, key(), installation.id <> ":" <> installation.project_ref)
    |> Base.url_encode64(padding: false)
  end

  defp key do
    secret = Lagrange.Config.fetch_env!(:lagrange_kernel, :token_signing_secret)
    Plug.Crypto.KeyGenerator.generate(secret, @salt)
  end

  defp bearer(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _rest] -> String.trim(token)
      _none -> nil
    end
  end

  defp json(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(body))
  end
end
