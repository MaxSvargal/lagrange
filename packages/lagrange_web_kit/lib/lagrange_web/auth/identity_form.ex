defmodule LagrangeWeb.Auth.IdentityForm do
  @moduledoc """
  The front door's sign-in and registration forms (`accounts/FR-025`).

  A real form: `action` is the strategy's route, so without JavaScript it
  posts there and `LagrangeWeb.AuthController` answers. Over the socket each
  field is checked as it is left and on submit, and every refusal is said
  under the field it is about. A sign-in that passes posts the same form to
  its action (`phx-trigger-action`); a registration that passes is created
  here and the parent is told, so the panel becomes the wait in place.

  The parent receives `{:identity_registered, address}` and
  `{:identity_unconfirmed, address}`. An unconfirmed sign-in mails nothing;
  the parent offers `resend_confirmation/2` (`accounts/FR-083`).

  A `:password_adornment` slot, given the input's id, renders inside each
  password field's box; the product draws its own control there.

  With a studio relying party configured, the sign-in form also offers
  passkeys through the browser's autofill (`accounts/FR-028`).

  A sign-in or registration is counted by `LagrangeWeb.Auth.Throttle` first,
  against the `client` source the parent passes.

  The parent passes the session's `return_to`; when it is an invitation's
  page, a registration names that invitation, so the inviting organization
  judges the password (`accounts/FR-071`).
  """
  @moduledoc tier: :public
  use LagrangeWeb, :live_component

  alias AshAuthentication.Phoenix.Components.Password
  alias Lagrange.Accounts.ConfirmationResend
  alias Lagrange.Accounts.User
  alias LagrangeWeb.Auth.Refusal
  alias LagrangeWeb.Auth.Throttle

  @fields %{
    sign_in: [:email, :password],
    register: [:email, :password, :password_confirmation]
  }

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:inner_block, fn -> [] end)
      |> assign_new(:password_adornment, fn -> [] end)
      |> assign_new(:overrides, fn -> [AshAuthentication.Phoenix.Overrides.Default] end)
      |> assign_new(:refusal, fn -> assigns[:refusal] end)
      |> assign_new(:params, fn -> %{"email" => assigns[:email] || ""} end)
      |> assign_new(:errors, fn -> %{} end)
      |> assign_new(:shown, fn -> MapSet.new() end)
      |> assign_new(:trigger_action, fn -> false end)

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:form, to_form(assigns.params, as: "user", id: assigns.id))
      |> assign(:fields, @fields[assigns.action])
      |> assign(:path, strategy_path(assigns.strategy, assigns.action))
      |> assign(:passkey?, passkey?(assigns.action))
      |> assign(:invitation_id, invitation_id(assigns.action, assigns[:return_to]))

    ~H"""
    <div>
      <.form
        :let={form}
        for={@form}
        id={@id}
        action={@path}
        method="post"
        phx-change="change"
        phx-submit="submit"
        phx-target={@myself}
        phx-trigger-action={@trigger_action}
        phx-hook=".PasskeyAutofill"
        data-passkey-options={@passkey? && ~p"/auth/user/passkey/options"}
        data-passkey-sign-in={@passkey? && ~p"/auth/user/passkey/sign_in"}
        class={override(@overrides, form_component(@action), :form_class)}
      >
        <div :for={field <- @fields} class={override(@overrides, :field_class)}>
          <label for={form[field].id} class={override(@overrides, :label_class)}>
            {field_label(field)}
          </label>
          <div class="relative">
            <input
              id={form[field].id}
              name={form[field].name}
              type={input_type(field)}
              value={form[field].value}
              autocomplete={autocomplete(@action, field, @passkey?)}
              required
              minlength={@action == :register && field == :password && min_length()}
              phx-debounce="blur"
              aria-invalid={to_string(error(@errors, @shown, field) != nil)}
              aria-describedby={error(@errors, @shown, field) && "#{form[field].id}-error"}
              class={[
                override(
                  @overrides,
                  if(error(@errors, @shown, field), do: :input_class_with_error, else: :input_class)
                ),
                field != :email && @password_adornment != [] && "pr-10"
              ]}
            />
            {if field != :email, do: render_slot(@password_adornment, form[field].id)}
          </div>
          <p
            :if={message = error(@errors, @shown, field)}
            id={"#{form[field].id}-error"}
            data-part="field-error"
            class={override(@overrides, :error_ul)}
          >
            {message}
          </p>
        </div>

        <input
          :if={@invitation_id}
          type="hidden"
          name={@form[:invitation_id].name}
          value={@invitation_id}
        />

        <p
          phx-no-format
          id={"#{@id}-refusal"}
          data-part="identity-refusal"
          role="alert"
          class="mb-ax-300 basis-full text-sm text-on-destructive empty:hidden"
        >{@refusal}</p>

        {render_slot(@inner_block, form)}

        <button
          type="submit"
          class={override(@overrides, :submit_class)}
          disabled={@trigger_action}
          phx-disable-with={
            translate(override(@overrides, form_component(@action), :disable_button_text))
          }
        >
          {translate(
            override(
              @overrides,
              form_component(@action),
              if(@trigger_action, do: :disable_button_text, else: :button_text)
            )
          )}
        </button>
      </.form>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".PasskeyAutofill">
        import hook from "lagrange_web_kit/js/passkey/autofill.js";
        export default hook;
      </script>
    </div>
    """
  end

  @impl true
  def handle_event("change", %{"user" => params}, socket) do
    touched =
      Enum.filter(@fields[socket.assigns.action], fn field ->
        not Map.has_key?(params, "_unused_#{field}") and
          Map.get(params, to_string(field), "") != ""
      end)

    params = Map.take(params, Enum.map(@fields[socket.assigns.action], &to_string/1))

    {:noreply,
     socket
     |> assign(:params, params)
     |> assign(:shown, MapSet.union(socket.assigns.shown, MapSet.new(touched)))
     |> assign(:errors, check(socket.assigns.action, params))}
  end

  def handle_event("submit", %{"user" => params}, socket) do
    socket =
      socket
      |> assign(:params, Map.take(params, Enum.map(@fields[socket.assigns.action], &to_string/1)))
      |> assign(:shown, MapSet.new(@fields[socket.assigns.action]))
      |> assign(:refusal, nil)

    {:noreply, submit(socket.assigns.action, params, socket)}
  end

  defp submit(:register, params, socket) do
    with :ok <- Throttle.register(socket.assigns[:client]),
         {:ok, user} <- create(params) do
      send(self(), {:identity_registered, to_string(user.email)})
      socket
    else
      {:limited, seconds} -> limited(socket, seconds)
      {:error, error} -> refuse(socket, error)
    end
  end

  defp submit(:sign_in, params, socket) do
    source = socket.assigns[:client]

    with :ok <- Throttle.sign_in(params["email"], source),
         {:ok, _user} <- sign_in(params) do
      Throttle.proven(params["email"], source)
      assign(socket, :trigger_action, true)
    else
      {:limited, seconds} ->
        limited(socket, seconds)

      {:error, error} ->
        if Refusal.unconfirmed?(error) do
          send(self(), {:identity_unconfirmed, String.trim(params["email"] || "")})
          socket
        else
          refuse(socket, error)
        end
    end
  end

  @doc """
  Mails a new confirmation link to the unconfirmed account at `address`, if
  there is one, within `LagrangeWeb.Auth.Throttle.resend/2`. Answers `:ok`
  whether or not one was sent (`accounts/FR-083`).
  """
  @spec resend_confirmation(String.t() | nil, Throttle.Source.t() | nil) ::
          Throttle.verdict()
  def resend_confirmation(address, source) do
    address = String.trim(address || "")

    with :ok <- Throttle.resend(address, source) do
      resend(address)
      :ok
    end
  end

  defp limited(socket, seconds) do
    socket
    |> assign(:errors, %{})
    |> assign(:refusal, Throttle.message(seconds))
  end

  defp refuse(socket, error) do
    described = Refusal.describe(error)

    errors =
      for {field, message} <- described,
          field in @fields[socket.assigns.action],
          into: %{},
          do: {field, message}

    refusal =
      described
      |> Enum.reject(fn {field, _message} -> Map.has_key?(errors, field) end)
      |> Enum.map_join(" ", &elem(&1, 1))

    socket
    |> assign(:errors, errors)
    |> assign(:refusal, if(refusal == "", do: nil, else: refusal))
  end

  defp check(:register, params) do
    User
    |> Ash.Changeset.for_create(:register_with_password, params, context: context())
    |> Map.fetch!(:errors)
    |> by_field()
  end

  defp check(:sign_in, params) do
    User
    |> Ash.Query.for_read(:sign_in_with_password, params, context: context())
    |> Map.fetch!(:errors)
    |> by_field()
  end

  defp by_field([]), do: %{}

  defp by_field(errors) do
    errors
    |> Refusal.describe()
    |> Enum.reject(fn {field, _message} -> is_nil(field) end)
    |> Enum.reverse()
    |> Map.new()
  end

  defp create(params) do
    User
    |> Ash.Changeset.for_create(:register_with_password, params, context: context())
    |> Ash.create()
  end

  defp sign_in(params) do
    User
    |> Ash.Query.for_read(:sign_in_with_password, params, context: context())
    |> Ash.read_one()
  end

  defp resend(address) do
    case Lagrange.Accounts.get_user_by_email(address, authorize?: false) do
      {:ok, %User{} = user} -> ConfirmationResend.resend(user)
      _none -> :ok
    end
  end

  defp context do
    %{
      strategy: AshAuthentication.Info.strategy!(User, :password),
      token_type: :sign_in,
      private: %{ash_authentication?: true}
    }
  end

  defp error(errors, shown, field) do
    if MapSet.member?(shown, field), do: Map.get(errors, field)
  end

  defp strategy_path(strategy, action) do
    {route, _phase} =
      strategy
      |> AshAuthentication.Strategy.routes()
      |> Enum.find(&(elem(&1, 1) == action))

    Path.join("/auth", route)
  end

  defp min_length do
    User
    |> Ash.Resource.Info.action(:register_with_password)
    |> Map.fetch!(:arguments)
    |> Enum.find(&(&1.name == :password))
    |> Map.fetch!(:constraints)
    |> Keyword.get(:min_length)
  end

  defp field_label(:email), do: gettext("Email")
  defp field_label(:password), do: gettext("Password")
  defp field_label(:password_confirmation), do: gettext("Confirm password")

  defp input_type(:email), do: "email"
  defp input_type(_password), do: "password"

  defp autocomplete(:sign_in, :email, true), do: "username webauthn"
  defp autocomplete(_action, :email, _passkey?), do: "username"
  defp autocomplete(:sign_in, :password, _passkey?), do: "current-password"
  defp autocomplete(:register, _password, _passkey?), do: "new-password"

  defp passkey?(:sign_in),
    do:
      Lagrange.Accounts.SignIn.method?(:passkey) and
        match?({:ok, _rp}, Lagrange.Passkeys.relying_party(:studio))

  defp passkey?(_register), do: false

  defp invitation_id(:register, "/invitations/" <> id) do
    case Ecto.UUID.cast(URI.decode(id)) do
      {:ok, id} -> id
      :error -> nil
    end
  end

  defp invitation_id(_action, _return_to), do: nil

  defp form_component(:sign_in), do: Password.SignInForm
  defp form_component(:register), do: Password.RegisterForm

  defp translate(text) when is_binary(text), do: Gettext.gettext(LagrangeWeb.Gettext, text)
  defp translate(text), do: text

  defp override(overrides, key), do: override(overrides, Password.Input, key)

  defp override(overrides, component, key) do
    Enum.find_value(overrides, fn module -> Map.get(module.overrides(), {component, key}) end)
  end
end
