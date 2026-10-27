defmodule LagrangeWeb.Shell.Live do
  @moduledoc """
  A product's studio LiveView is a use of the shell (`web-shell/FR-402`,
  `web-shell/FR-405`). The view declares its panes in `c:panes/0`; the shell
  checks them once the view compiles, `__panes__/0` builds the registry, and
  `on_mount` puts it on the socket as the `panes` assign.
  `use LagrangeWeb.Shell.Live, panes: [...]` defines `panes/0` from the list.
  """
  @moduledoc tier: :extension

  alias LagrangeWeb.Shell.Panes

  @callback panes() :: [artifacts: map(), asks: map()]

  defmacro __using__(opts) do
    declared =
      case Keyword.fetch(opts, :panes) do
        {:ok, panes} ->
          quote do
            @impl LagrangeWeb.Shell.Live
            def panes, do: unquote(panes)
          end

        :error ->
          nil
      end

    quote do
      @behaviour LagrangeWeb.Shell.Live
      @after_compile LagrangeWeb.Shell.Live

      unquote(declared)

      @doc false
      def __panes__, do: LagrangeWeb.Shell.Panes.new!(panes())

      require Phoenix.LiveView
      Phoenix.LiveView.on_mount({LagrangeWeb.Shell.Live, :panes})
    end
  end

  @doc false
  def __after_compile__(env, _bytecode) do
    unless Module.defines?(env.module, {:panes, 0}, :def) do
      raise ArgumentError,
            "#{inspect(env.module)} uses LagrangeWeb.Shell.Live but defines no panes/0"
    end

    Panes.new!(env.module.panes())
  end

  @doc false
  def on_mount(:panes, _params, _session, socket),
    do: {:cont, Phoenix.Component.assign(socket, :panes, socket.view.__panes__())}
end
