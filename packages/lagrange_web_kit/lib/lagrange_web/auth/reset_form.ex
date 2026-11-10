defmodule LagrangeWeb.Auth.ResetForm do
  @moduledoc """
  The password-reset request form, replacing
  `AshAuthentication.Phoenix.Components.Password.ResetForm` through the
  `:reset_form_module` override.

  ## Why a replacement and not an override

  The library's form does not show the form's own errors, nor a refusal:
  `handle_event("submit", ...)` debug-logs them, blanks the form and puts a
  flash. This component renders the outcome **inline, inside the card**,
  next to the button that was just pressed.

  The answer is the same whether or not an account has the address
  (`Lagrange.Accounts.PasswordReset`). Only a request `LagrangeWeb.Auth.Throttle`
  holds back, counted by address and the `client` source the parent passes, or one
  that could not be queued, is answered differently.
  """
  @moduledoc tier: :public

  use LagrangeWeb, :live_component

  @overridden_component AshAuthentication.Phoenix.Components.Password.ResetForm

  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.PasswordReset
  alias LagrangeWeb.Auth.Throttle
  alias LagrangeWeb.Shell.UI.Button
  alias LagrangeWeb.Shell.UI.Form
  alias LagrangeWeb.Shell.UI.Input
  alias Phoenix.LiveView.Rendered
  alias Phoenix.LiveView.Socket

  @doc false
  @impl true
  @spec update(map(), Socket.t()) :: {:ok, Socket.t()}
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign_new(:inner_block, fn -> nil end)
     |> assign_new(:overrides, fn -> [AshAuthentication.Phoenix.Overrides.Default] end)
     |> assign_new(:label, fn -> false end)
     |> assign_new(:email, fn -> nil end)
     |> assign(:form, blank_form(assigns[:id], assigns[:email]))
     |> assign_new(:outcome, fn -> nil end)}
  end

  @doc false
  @impl true
  @spec render(Socket.assigns()) :: Rendered.t() | no_return
  def render(assigns) do
    ~H"""
    <div class={override(@overrides, :root_class)}>
      <h2 :if={@label} class={override(@overrides, :label_class)}>{@label}</h2>

      <.form
        :let={form}
        id={@form.id}
        for={@form}
        action={~p"/reset"}
        method="post"
        phx-submit="submit"
        phx-change="change"
        phx-target={@myself}
        class={override(@overrides, :form_class)}
      >
        <Form.form_item class={override(@overrides, :field_class)}>
          <Form.form_label field={form[:email]}>{gettext("Email")}</Form.form_label>
          <Input.input field={form[:email]} type="email" autocomplete="username" required />
          <Form.form_message field={form[:email]} />
        </Form.form_item>

        <div :if={@inner_block} class={override(@overrides, :slot_class)}>
          {render_slot(@inner_block, form)}
        </div>

        <Button.button
          type="submit"
          class={override(@overrides, :submit_class) || "w-full"}
          phx-disable-with={translate(override(@overrides, :disable_button_text))}
        >
          {translate(override(@overrides, :button_text))}
        </Button.button>
      </.form>

      <p :if={@outcome} class={outcome_class(@outcome)} id={"#{@id}-outcome"} role="status">
        {outcome_message(@outcome)}
      </p>
    </div>
    """
  end

  @doc false
  @impl true
  @spec handle_event(String.t(), map(), Socket.t()) :: {:noreply, Socket.t()}
  def handle_event("change", params, socket) do
    {:noreply, assign(socket, form: form(socket, params(params)))}
  end

  def handle_event("submit", params, socket) do
    params = params(params)
    address = Map.get(params, "email", "")

    outcome =
      with :ok <- Throttle.reset(address, socket.assigns[:client]) do
        PasswordReset.request(address, locale())
      end

    {:noreply,
     socket
     |> assign(:outcome, outcome)
     |> assign(:form, form(socket, params))}
  end

  defp params(params), do: Map.get(params, "user", %{})

  defp locale do
    case Locale.match(Gettext.get_locale()) do
      {:ok, locale} -> locale
      _unknown -> Locale.default()
    end
  end

  defp blank_form(id, email),
    do: to_form(%{"email" => email || ""}, as: :user, id: form_id(id))

  defp form(socket, params), do: to_form(params, as: :user, id: socket.assigns.form.id)

  # The sign-in page renders this component alongside the sign-in and register
  # forms, so the default `id` of `"user"` -- taken from the `as:` -- would not
  # be the unique DOM id LiveView needs.
  defp form_id(nil), do: "user-password-reset"
  defp form_id(id), do: "#{id}-form"

  # `Overridable.override_for/3` is a macro that keys on the *calling* module,
  # so it cannot be used to read another component's settings. This reads the
  # same maps it would, under the library component's key -- the overrides for
  # the reset form stay where an operator expects to find them, in
  # `LagrangeWeb.AuthOverrides`, next to every other auth override.
  #
  # The field wrapper and the submit are read under `Password.Input`'s key, the
  # same key the sign-in and register forms read theirs under, so one override
  # module styles all three forms' fields and buttons alike.
  defp translate(text) when is_binary(text), do: Gettext.gettext(LagrangeWeb.Gettext, text)
  defp translate(text), do: text

  defp override(overrides, key) when key in [:field_class, :submit_class],
    do: override(overrides, AshAuthentication.Phoenix.Components.Password.Input, key)

  defp override(overrides, key), do: override(overrides, @overridden_component, key)

  defp override(overrides, component, key) do
    Enum.reduce_while(overrides, nil, fn module, value ->
      case Map.fetch(module.overrides(), {component, key}) do
        {:ok, found} -> {:halt, found}
        :error -> {:cont, value}
      end
    end)
  end

  defp outcome_class(:ok), do: "mt-4 text-sm text-on-positive"
  defp outcome_class(_), do: "mt-4 text-sm text-on-destructive"

  @doc false
  def outcome_message(:ok),
    do:
      gettext(
        "If an account exists for that address, password reset instructions are on their way. Check your inbox."
      )

  def outcome_message({:limited, seconds}), do: Throttle.message(seconds)

  def outcome_message({:error, _reason}),
    do: gettext("We could not send the email just now. Please try again in a few minutes.")
end
