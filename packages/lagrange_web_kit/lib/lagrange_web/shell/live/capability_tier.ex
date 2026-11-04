defmodule LagrangeWeb.Shell.Live.CapabilityTier do
  @moduledoc """
  Establishes a LiveView's capability tier and keeps it current (FR-008b,
  SC-016). The tier itself, what it admits and the reporter element are
  `LagrangeWeb.Shell.CapabilityTier`'s; this is the socket and
  telemetry half.

      on_mount LagrangeWeb.Shell.Live.CapabilityTier

  ## Where the width comes from

    * `get_connect_params/1` on the **connected** mount, so a desktop renders
      its tier on the first connected paint (`viewport_width` in `app.js`).
    * the reporter hook's `"capability-tier:viewport"` on every resize.

  ⚠️ There is no `phx-window-resize` binding (LiveView binds window variants
  only for key, focus and blur), so without the reporter a tier never changes
  after mount.

  ## Before the client reports: `:viewing`

  A dead render has no width. FR-008a guarantees viewing at every width, so it
  is the only default that cannot be a false promise; a desktop briefly reads
  "editing unavailable" until connect.

  ## Telemetry (Principle VII)

  `:established` on the connected mount, `:changed` on a tier crossing only.
  Metadata: `tenant_id` (not a metric tag), `project_id`, `session_id`.

  ⚠️ Never on the dead mount: it has no width, so every session would count
  twice.
  """
  @moduledoc tier: :public
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1, get_connect_params: 1]

  alias LagrangeWeb.Shell.CapabilityTier

  @default_tier :viewing

  # ⚠️ The SC-016 test writes these two names out itself rather than reading
  # this: a list taken from the implementation would exempt what it added.
  @assigns [:capability_tier, :viewport_width_px]

  @doc """
  Assigns `:capability_tier` and `:viewport_width_px`, and attaches a
  `handle_event` hook for the reporter's resize pushes.
  """
  def on_mount(:default, _params, _session, socket) do
    socket =
      socket
      |> assign_tier(reported_width(socket))
      |> attach_hook(:capability_tier_viewport, :handle_event, &handle_viewport/3)

    if connected?(socket) do
      emit(:established, socket, socket.assigns.capability_tier, socket.assigns.viewport_width_px)
    end

    {:cont, socket}
  end

  defp handle_viewport("capability-tier:viewport", %{"width" => width}, socket) do
    {:halt, assign_tier(socket, width)}
  end

  defp handle_viewport(_event, _params, socket), do: {:cont, socket}

  @doc """
  Sets the tier from a client-reported width, emitting `:changed` on a
  crossing. `nil` (not reported) leaves the default or the last known tier.

  ⚠️ Writes only `#{inspect(@assigns)}`: every other assign passes through, which
  is SC-016's structural half. Also the coercion boundary: strings, fractions
  and nonsense are normalised here once, so `CapabilityTier.for_width/1` stays
  partial.
  """
  @spec assign_tier(Phoenix.LiveView.Socket.t(), term()) :: Phoenix.LiveView.Socket.t()
  def assign_tier(socket, width_px), do: put_tier(socket, sanitize(width_px))

  # ⚠️ A malformed resize is not evidence the window shrank: once established,
  # keep the last tier rather than drop a desktop to `:viewing`.
  defp put_tier(socket, nil) do
    case socket.assigns[:capability_tier] do
      nil ->
        socket
        |> assign(:capability_tier, @default_tier)
        |> assign(:viewport_width_px, nil)

      _already_established ->
        socket
    end
  end

  defp put_tier(socket, width_px) when is_integer(width_px) and width_px > 0 do
    previous = socket.assigns[:capability_tier]
    tier = CapabilityTier.for_width(width_px)

    # A crossing only; establishment is `on_mount/4`'s.
    if previous && previous != tier do
      emit(:changed, socket, tier, width_px, previous)
    end

    socket
    |> assign(:capability_tier, tier)
    |> assign(:viewport_width_px, width_px)
  end

  # Anything not a positive width is "not reported", never a guessed number.
  defp sanitize(width) when is_integer(width) and width > 0, do: width
  defp sanitize(width) when is_float(width) and width > 0, do: round(width)

  defp sanitize(width) when is_binary(width) do
    case Integer.parse(width) do
      {n, _rest} when n > 0 -> n
      _ -> nil
    end
  end

  defp sanitize(_width), do: nil

  defp reported_width(socket) do
    if connected?(socket) do
      case get_connect_params(socket) do
        %{"viewport_width" => width} -> sanitize(width)
        _ -> nil
      end
    end
  end

  defp emit(event, socket, tier, width_px, previous \\ nil) do
    :telemetry.execute(
      [:lagrange, :web, :capability_tier, event],
      %{count: 1, width_px: width_px || 0},
      Map.merge(attribution(socket), %{
        tier: tier,
        from: previous,
        to: tier,
        width_px: width_px
      })
    )
  end

  defp attribution(socket) do
    %{
      tenant_id: tenant_id(socket.assigns[:scope]),
      # Read from the assign, not hardcoded, so no edit is needed once one is set.
      project_id: socket.assigns[:project_id],
      session_id: socket.id
    }
  end

  defp tenant_id(%{tenant: %{id: id}}), do: id
  defp tenant_id(_), do: nil
end
