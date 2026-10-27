defmodule LagrangeAdminWeb.EventGuard do
  @moduledoc """
  Keeps a custom admin LiveView up whatever event reaches it; added as a
  `@before_compile` by `use LagrangeAdminWeb, :live_view`.

  An event that raises or has no clause is logged with the view and event
  name, and the socket is kept as it was, with a flash: a crash would cost
  the operator what they had typed. Backpex screens rely on
  `LagrangeAdminWeb.LiveResource`'s guard hook instead.
  """
  @moduledoc tier: :internal

  require Logger

  @failed "That did not work. Nothing changed, and it has been logged."

  defmacro __before_compile__(env) do
    if Module.defines?(env.module, {:handle_event, 3}) do
      quote do
        defoverridable handle_event: 3

        @impl Phoenix.LiveView
        def handle_event(event, params, socket) do
          super(event, params, socket)
        rescue
          error ->
            LagrangeAdminWeb.EventGuard.refuse(__MODULE__, event, error, __STACKTRACE__, socket)
        end
      end
    else
      quote do
        @impl Phoenix.LiveView
        def handle_event(event, _params, socket),
          do: LagrangeAdminWeb.EventGuard.ignore(__MODULE__, event, socket)
      end
    end
  end

  # The error's kind and where it was raised, never its message or the
  # arguments on the stack: either can hold the socket, and the socket holds
  # the operator's session token.
  @doc false
  def refuse(view, event, error, stacktrace, socket) do
    stacktrace =
      Enum.map(stacktrace, fn
        {module, function, args, location} when is_list(args) ->
          {module, function, length(args), location}

        entry ->
          entry
      end)

    Logger.error(
      "admin #{inspect(view)} could not handle #{inspect(event)}: " <>
        inspect(error.__struct__) <> "\n" <> Exception.format_stacktrace(stacktrace)
    )

    {:noreply, Phoenix.LiveView.put_flash(socket, :error, @failed)}
  end

  @doc false
  def ignore(view, event, socket) do
    Logger.error("admin #{inspect(view)} has no handler for #{inspect(event)}")
    {:noreply, socket}
  end
end
