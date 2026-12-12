defmodule LagrangeWeb.Live.PasswordLive do
  @moduledoc """
  The password page at `/account/password` (`web-shell/FR-424`): the
  signed-in person sets a new password with their current one, keeping this
  session and ending their others (`accounts/FR-065`). An organization that
  asks for a new password sends the person here; a password its rules accept
  takes them back to the page they asked for.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :live_view

  import LagrangeWeb.Shell.UI.Button
  import LagrangeWeb.Shell.UI.Input

  @fields ~w(current_password password password_confirmation)

  @impl true
  def mount(_params, session, socket) do
    {:ok,
     socket
     |> assign(:page_title, gettext("Password"))
     |> assign(:session_token, session["user_token"])
     |> assign(:return_to, local_path(session["return_to"]))
     |> assign(:errors, %{})}
  end

  @impl true
  def handle_event("save", %{"password" => params}, socket) do
    user = socket.assigns.current_user

    arguments =
      params
      |> Map.take(@fields)
      |> Map.put("session_token", socket.assigns.session_token)

    user
    |> Ash.Changeset.for_update(:change_password, arguments, actor: user)
    |> Ash.update()
    |> case do
      {:ok, _user} ->
        {:noreply,
         socket
         |> put_flash(:info, gettext("Your password was changed."))
         |> redirect(to: socket.assigns.return_to)}

      {:error, error} ->
        {:noreply, assign(socket, :errors, errors(error))}
    end
  end

  defp errors(error) do
    error
    |> Ash.Error.to_error_class()
    |> Map.get(:errors, [])
    |> Enum.reduce(%{}, fn error, acc ->
      field = error |> Map.get(:field) |> field_name()
      Map.update(acc, field, [message(error)], &(&1 ++ [message(error)]))
    end)
  end

  defp field_name(field) when is_atom(field) and not is_nil(field) do
    name = Atom.to_string(field)
    if name in @fields, do: name, else: "password"
  end

  defp field_name(_field), do: "password"

  defp message(%{message: message} = error) when is_binary(message) do
    Enum.reduce(Map.get(error, :vars, []), message, fn {key, value}, text ->
      String.replace(text, "%{#{key}}", to_string(value))
    end)
  end

  defp message(error), do: Exception.message(error)

  defp local_path("/" <> rest = path) do
    if String.starts_with?(rest, ["/", "\\"]), do: "/", else: path
  end

  defp local_path(_other), do: "/"

  @impl true
  def render(assigns) do
    ~H"""
    <div class="grid min-h-dvh place-items-start justify-center bg-background p-4 text-foreground">
      <section
        id="password-dialog"
        aria-labelledby="password-title"
        class="mt-12 flex w-full max-w-lg flex-col gap-ax-200 rounded-lg border border-border bg-card p-ax-300"
      >
        <h1 id="password-title" class="text-lg font-semibold">{gettext("Set a new password")}</h1>

        <form id="password-form" phx-submit="save" class="flex flex-col gap-ax-150">
          <div :for={
            {field, label, autocomplete} <- [
              {"current_password", gettext("Current password"), "current-password"},
              {"password", gettext("New password"), "new-password"},
              {"password_confirmation", gettext("Confirm the new password"), "new-password"}
            ]
          }>
            <label for={"password-#{field}"} class="text-sm font-medium">{label}</label>
            <.input
              id={"password-#{field}"}
              name={"password[#{field}]"}
              type="password"
              value=""
              autocomplete={autocomplete}
              required
            />
            <p
              :for={message <- Map.get(@errors, field, [])}
              data-error-for={field}
              class="text-sm text-destructive"
            >
              {message}
            </p>
          </div>

          <.button type="submit">{gettext("Change password")}</.button>
        </form>

        <.link href={LagrangeWeb.Auth.Door.path(@socket, "reset")} class="text-sm underline">
          {gettext("Forgot your current password? Get a reset link by mail")}
        </.link>
      </section>
    </div>
    """
  end
end
