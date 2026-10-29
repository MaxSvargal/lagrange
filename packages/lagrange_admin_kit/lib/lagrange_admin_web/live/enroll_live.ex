defmodule LagrangeAdminWeb.EnrollLive do
  @moduledoc """
  The page an enrollment link opens (`/enroll?token=...`).

  `#enroll-passkey` registers a passkey through `:enroll_with_passkey`
  (`operators/FR-014`), whatever the password flag says. With the flag on,
  the password-and-code form sits beside it: the TOTP secret is generated on
  the connected mount and lives in this process only, never in the static
  render, a URL or the session. Either way the token is spent only when the
  enrollment commits, so a failed attempt keeps the link.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias AshAuthentication.Jwt
  alias Lagrange.Operators.Operator
  alias Lagrange.Operators.Totp

  @impl true
  def mount(params, _session, socket) do
    socket =
      socket
      |> assign(:page_title, "Set up your admin access")
      |> assign(
        :password_auth?,
        Lagrange.Config.get_env(:lagrange_platform, :operator_password_auth?) == true
      )
      |> assign(:token, params["token"])
      |> assign(:secret, nil)

    case operator_for(params["token"]) do
      {:ok, operator} -> {:ok, ready(socket, operator)}
      :error -> {:ok, assign(socket, :operator, nil)}
    end
  end

  defp ready(socket, operator) do
    socket =
      socket
      |> assign(:operator, operator)
      |> assign(:form, to_form(%{"password" => "", "totp_code" => ""}, as: :enroll))
      |> assign(:errors, [])
      |> assign(:passkey_status, nil)

    if connected?(socket), do: assign(socket, :secret, Totp.new_secret()), else: socket
  end

  # The signature and the subject are checked here, to say early that a link
  # is dead; `:enroll` checks the stored token again when it is spent.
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

  # A dead link, or a page not yet connected, has nothing to enroll.
  @impl true
  def handle_event(_event, _params, %{assigns: %{operator: nil}} = socket), do: {:noreply, socket}
  def handle_event(_event, _params, %{assigns: %{secret: nil}} = socket), do: {:noreply, socket}

  def handle_event("enroll_passkey", _params, socket) do
    case Lagrange.Operators.passkey_registration(socket.assigns.operator) do
      {:ok, options} ->
        {:noreply,
         socket |> assign(:passkey_status, nil) |> push_event("passkey:create", options)}

      {:error, _reason} ->
        {:noreply,
         assign(socket, :passkey_status, "Passkeys are not available on this deployment.")}
    end
  end

  def handle_event(
        "passkey:created",
        %{"challengeId" => challenge_id, "credential" => credential},
        socket
      )
      when is_map(credential) do
    %{operator: operator, token: token} = socket.assigns

    case Lagrange.Operators.enroll_operator_with_passkey(
           operator,
           token,
           challenge_id,
           credential
         ) do
      {:ok, _enrolled} ->
        {:noreply,
         socket
         |> put_flash(:info, "You are set up. Sign in with your passkey.")
         |> redirect(to: ~p"/sign-in")}

      {:error, error} ->
        if Enum.any?(messages(error), &match?({:token, _}, &1)) do
          {:noreply, assign(socket, :operator, nil)}
        else
          {:noreply,
           assign(socket, :passkey_status, "That passkey could not be set up. Try again.")}
        end
    end
  end

  def handle_event("passkey:created", _params, socket) do
    {:noreply, assign(socket, :passkey_status, "That passkey could not be set up. Try again.")}
  end

  def handle_event("passkey:failed", _params, socket) do
    {:noreply,
     assign(socket, :passkey_status, "No passkey was created. Try again, or use another device.")}
  end

  def handle_event("passkey:unsupported", _params, socket) do
    {:noreply,
     assign(socket, :passkey_status, "This browser cannot create passkeys. Use another device.")}
  end

  def handle_event("validate", %{"enroll" => params}, socket) do
    {:noreply, assign(socket, :form, to_form(params, as: :enroll))}
  end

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
      {:ok, _enrolled} ->
        {:noreply,
         socket
         |> put_flash(:info, "You are set up. Sign in with your password and a code.")
         |> redirect(to: ~p"/sign-in")}

      {:error, error} ->
        errors = messages(error)

        if Enum.any?(errors, &match?({:token, _}, &1)) do
          {:noreply, assign(socket, :operator, nil)}
        else
          form_errors = for {field, message} <- errors, field != :base, do: {field, {message, []}}
          form = to_form(params, as: :enroll, errors: form_errors, action: :validate)
          {:noreply, socket |> assign(:form, form) |> assign(:errors, errors)}
        end
    end
  end

  defp messages(%{errors: errors}) do
    Enum.map(errors, fn
      %{field: field, message: message} when is_atom(field) and not is_nil(field) ->
        {field, message}

      %Ash.Error.Forbidden.Policy{} ->
        {:base, "password sign-in is turned off on this deployment"}

      other ->
        {:base, Exception.message(other)}
    end)
  end

  defp base_errors(errors), do: for({:base, message} <- errors, do: message)

  defp qr_svg(email, secret) do
    email
    |> Totp.otpauth_uri(secret)
    |> EQRCode.encode()
    |> EQRCode.svg(width: 200, viewbox: true)
    |> Phoenix.HTML.raw()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} title="Set up your admin access">
      <%= cond do %>
        <% @operator == nil -> %>
          <p id="enroll-link-dead" class="text-base-content/80">
            This enrollment link is used, expired or not valid. Ask whoever runs
            the deployment for a new one.
          </p>
        <% @secret == nil -> %>
          <p class="text-base-content/60">Preparing your setup…</p>
        <% true -> %>
          <p class="text-sm text-base-content/80">
            Signing in as <strong>{@operator.email}</strong>.
          </p>

          <div id="enroll-passkey-offer" class="space-y-2">
            <button
              id="enroll-passkey"
              type="button"
              class="btn btn-primary w-full"
              phx-click="enroll_passkey"
              phx-hook=".PasskeyCreate"
            >
              Set up with a passkey
            </button>
            <p
              :if={@passkey_status}
              id="enroll-passkey-status"
              role="status"
              class="text-error text-sm"
            >
              {@passkey_status}
            </p>
          </div>

          <script :type={Phoenix.LiveView.ColocatedHook} name=".PasskeyCreate">
            import hook from "lagrange_web_kit/js/passkey/create.js";
            export default hook;
          </script>
      <% end %>

      <%= if @operator && @secret && @password_auth? do %>
        <div class="divider text-xs text-base-content/60">or with a password and a code</div>
        <p class="text-sm text-base-content/80">
          Scan this code with an authenticator app. It is shown once: this
          page will not show it again.
        </p>
        <div id="totp-qr" class="mx-auto w-56 rounded-box bg-white p-3 [&>svg]:w-full">
          {qr_svg(@operator.email, @secret)}
        </div>
        <p class="text-sm">
          No camera? Enter this key:
          <code id="totp-secret" class="block break-all select-all font-mono">
            {Base.encode32(@secret, padding: false)}
          </code>
        </p>

        <ul :if={base_errors(@errors) != []} class="text-error text-sm">
          <li :for={message <- base_errors(@errors)}>{message}</li>
        </ul>

        <.form
          for={@form}
          id="enroll-form"
          phx-change="validate"
          phx-submit="enroll"
          class="space-y-1"
        >
          <.input
            field={@form[:password]}
            type="password"
            label="Password (at least 12 characters)"
            autocomplete="new-password"
            minlength="12"
            maxlength="72"
            required
          />
          <.input
            field={@form[:totp_code]}
            type="text"
            label="Code from your authenticator app"
            inputmode="numeric"
            autocomplete="one-time-code"
            pattern="[0-9]{6}"
            maxlength="6"
            required
          />
          <.button class="btn btn-primary w-full mt-2" phx-disable-with="Setting up…">
            Finish setup
          </.button>
        </.form>
      <% end %>
    </Layouts.app>
    """
  end
end
