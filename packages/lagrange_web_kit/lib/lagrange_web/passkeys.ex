defmodule LagrangeWeb.Passkeys do
  @moduledoc """
  The passkeys page flow shared by the person's page and the operator's:
  add over the socket, rename and confirmed remove.
  `:status` is set to an outcome, never to words; each page words its own.
  """
  @moduledoc tier: :public

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_event: 3]

  alias LagrangeWeb.Passkeys.Backend

  @type outcome ::
          nil
          | :unavailable
          | :not_added
          | :not_renamed
          | {:added, String.t()}
          | {:failed, String.t() | nil}
          | {:renamed, String.t()}
          | {:removed, String.t()}
          | {:not_removed, term()}

  @doc "Assigns the actor's passkeys and the page state."
  @spec mount(Phoenix.LiveView.Socket.t(), module()) :: Phoenix.LiveView.Socket.t()
  def mount(socket, backend) do
    socket
    |> assign(:status, nil)
    |> assign(:can_add?, true)
    |> assign(:confirming, nil)
    |> load(backend)
  end

  @spec handle_event(String.t(), map(), Phoenix.LiveView.Socket.t(), module()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_event("add", _params, socket, backend) do
    exclude = Enum.map(socket.assigns.passkeys, & &1.credential_id)

    case backend.registration(actor(socket), exclude) do
      {:ok, options} ->
        {:noreply, socket |> assign(:status, nil) |> push_event("passkey:create", options)}

      {:error, _reason} ->
        {:noreply, assign(socket, :status, :unavailable)}
    end
  end

  def handle_event(
        "passkey:created",
        %{"challengeId" => challenge_id, "credential" => credential},
        socket,
        backend
      )
      when is_map(credential) do
    case backend.register(actor(socket), challenge_id, credential) do
      {:ok, passkey} ->
        {:noreply, socket |> load(backend) |> assign(:status, {:added, passkey.name})}

      {:error, _error} ->
        {:noreply, assign(socket, :status, :not_added)}
    end
  end

  def handle_event("passkey:created", _params, socket, _backend),
    do: {:noreply, assign(socket, :status, :not_added)}

  def handle_event("passkey:failed", params, socket, _backend),
    do: {:noreply, assign(socket, :status, {:failed, params["name"]})}

  def handle_event("passkey:unsupported", _params, socket, _backend),
    do: {:noreply, assign(socket, :can_add?, false)}

  def handle_event("rename", %{"id" => id, "name" => name}, socket, backend) do
    with %{} = passkey <- find(socket, id),
         {:ok, renamed} <- backend.rename(actor(socket), passkey, name) do
      {:noreply, socket |> load(backend) |> assign(:status, {:renamed, renamed.name})}
    else
      _refused -> {:noreply, assign(socket, :status, :not_renamed)}
    end
  end

  def handle_event("remove", %{"id" => id}, socket, _backend),
    do: {:noreply, assign(socket, :confirming, find(socket, id))}

  def handle_event("cancel_remove", _params, socket, _backend),
    do: {:noreply, assign(socket, :confirming, nil)}

  def handle_event("confirm_remove", %{"id" => id}, socket, backend) do
    status =
      with %{} = passkey <- find(socket, id),
           :ok <- backend.remove(actor(socket), passkey) do
        {:removed, passkey.name}
      else
        {:error, error} -> {:not_removed, error}
        _gone -> {:not_removed, nil}
      end

    {:noreply, socket |> assign(:confirming, nil) |> load(backend) |> assign(:status, status)}
  end

  @doc "The passkey with `id` among the page's passkeys, or nil."
  @spec find(Phoenix.LiveView.Socket.t(), term()) :: Backend.passkey() | nil
  def find(socket, id), do: Enum.find(socket.assigns.passkeys, &(&1.id == id))

  defp load(socket, backend), do: assign(socket, :passkeys, backend.list(actor(socket)))

  defp actor(socket), do: socket.assigns.current_user
end
