defmodule LagrangeConsoleWeb.EnrollLive do
  @moduledoc """
  The page an operator's enrollment link opens (`/enroll?token=...`,
  `operators/FR-006`): it sets the password and the TOTP secret through
  `:enroll`. The secret is made on the connected mount and lives in this
  process only, never in the static render, a URL or the session. The token
  is spent only when the enrollment commits.
  """
  use LagrangeConsoleWeb, :live_view

  alias AshAuthentication.Jwt
  alias Lagrange.Operators.Operator
  alias Lagrange.Operators.Totp

  @impl Phoenix.LiveView
  def mount(params, _session, socket) do
    socket = assign(socket, token: params["token"], secret: nil, error: nil)

    case operator_for(params["token"]) do
      {:ok, operator} ->
        secret = if connected?(socket), do: Totp.new_secret()
        {:ok, assign(socket, operator: operator, secret: secret)}

      :error ->
        {:ok, assign(socket, :operator, nil)}
    end
  end

  @impl Phoenix.LiveView
  def handle_event("enroll", %{"enroll" => params}, socket) do
    %{operator: operator, token: token, secret: secret} = socket.assigns

    operator
    |> Ash.Changeset.for_update(:enroll, %{
      token: token,
      password: params["password"],
      totp_secret: secret,
      totp_code: String.trim(params["totp_code"] || "")
    })
    |> Ash.update()
    |> case do
      {:ok, _enrolled} -> {:noreply, redirect(socket, to: ~p"/sign-in")}
      {:error, error} -> {:noreply, assign(socket, :error, message(error))}
    end
  end

  defp operator_for(token) when is_binary(token) do
    with {:ok, %{"act" => "enroll", "sub" => subject}, Operator} <- Jwt.verify(token, Operator),
         {:ok, %Operator{hashed_password: nil} = operator} <-
           AshAuthentication.subject_to_user(subject, Operator, authorize?: false) do
      {:ok, operator}
    else
      _dead -> :error
    end
  end

  defp operator_for(_none), do: :error

  defp message(%{errors: errors}) do
    Enum.map_join(errors, "; ", fn
      %{field: field, message: message} when is_atom(field) and not is_nil(field) ->
        "#{field} #{message}"

      other ->
        Exception.message(other)
    end)
  end

  defp qr_svg(email, secret) do
    email
    |> Totp.otpauth_uri(secret)
    |> EQRCode.encode()
    |> EQRCode.svg(width: 200, viewbox: true)
    |> Phoenix.HTML.raw()
  end

  @impl Phoenix.LiveView
  def render(%{operator: nil} = assigns) do
    ~H"""
    <main class="sign-in">
      <h1>Lagrange Console</h1>
      <p class="error" role="alert" id="enroll-dead">
        This enrollment link is used, expired or wrong. Ask for a new one.
      </p>
    </main>
    """
  end

  def render(assigns) do
    ~H"""
    <main class="sign-in">
      <h1>Set up {to_string(@operator.email)}</h1>
      <p :if={@error} class="error" role="alert">{@error}</p>
      <div :if={@secret} id="totp-qr" style="background:#fff;padding:12px;width:224px">
        {qr_svg(to_string(@operator.email), @secret)}
      </div>
      <p :if={@secret}>
        No camera? Enter this key:
        <code id="totp-secret" style="word-break:break-all">{Base.encode32(@secret, padding: false)}</code>
      </p>
      <form id="enroll" phx-submit="enroll">
        <label>Password (12 characters or more)
        <input
          type="password"
          name="enroll[password]"
          autocomplete="new-password"
          minlength="12"
          required
        /></label>
        <label>
          Code from the authenticator
          <input
            type="text"
            name="enroll[totp_code]"
            inputmode="numeric"
            autocomplete="one-time-code"
            pattern="[0-9]{6}"
            maxlength="6"
            required
          />
        </label>
        <button type="submit">Set up</button>
      </form>
    </main>
    """
  end
end
