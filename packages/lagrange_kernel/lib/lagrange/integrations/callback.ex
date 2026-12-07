defmodule Lagrange.Integrations.Callback do
  @moduledoc """
  A provider's callback to one connection (`platform/FR-364`), at
  `/_integrations/<direction>/<connection id>` on the organization's host.
  As a plug it answers that path for the organization in
  `conn.assigns.tenant_id`, with `handlers:` naming, per direction, the
  function that gives the organization's handler:

      plug Lagrange.Integrations.Callback, handlers: [payments: &MyApp.Orders.for_tenant/1]

  The connection is found in that organization only; its provider verifies
  the callback and fetches what it names again with the connection's
  credentials, so the callback's body is never trusted. An unknown,
  archived or other organization's connection is 404 and reads nothing; a
  paused one is 503, so the provider sends it again.
  """
  @moduledoc tier: :public
  @behaviour Plug

  require Logger

  alias Lagrange.Integrations
  alias Lagrange.Integrations.Failure

  @impl Plug
  def init(opts), do: Map.new(Keyword.fetch!(opts, :handlers))

  @impl Plug
  def call(%Plug.Conn{method: "POST", path_info: ["_integrations", name, id]} = conn, handlers) do
    case Enum.find(handlers, fn {direction, _handler} -> Atom.to_string(direction) == name end) do
      {direction, handler} when is_binary(conn.assigns.tenant_id) ->
        tenant_id = conn.assigns.tenant_id
        {status, _outcome} = handle(tenant_id, direction, id, conn, handler.(tenant_id))
        conn |> Plug.Conn.send_resp(status, "") |> Plug.Conn.halt()

      _unrouted ->
        conn
    end
  end

  def call(conn, _handlers), do: conn

  @doc """
  Answers a callback for organization `tenant_id`'s connection `id` in
  `direction`, handing `handler` to the provider's `callback/3`:
  `{status, outcome}`.
  """
  @spec handle(Ash.UUID.t(), atom(), String.t(), Plug.Conn.t(), term()) ::
          {Plug.Conn.status(), term()}
  def handle(tenant_id, direction, id, %Plug.Conn{} = conn, handler) do
    tenant_id
    |> Integrations.use(direction, &answer(&1, &2, conn, handler), connection: id)
    |> status(direction, id)
  end

  defp answer(adapter, ctx, conn, handler) do
    if function_exported?(adapter, :callback, 3),
      do: adapter.callback(ctx, conn, handler),
      else: {404, {:error, :no_callback}}
  end

  defp status({status, _outcome} = answer, _direction, _id) when is_integer(status), do: answer

  defp status({:error, :paused}, _direction, _id), do: {503, {:error, :paused}}

  defp status({:error, :no_connection}, direction, id) do
    Logger.warning("a #{direction} callback names no connection #{inspect(id)}; nothing changed")
    {404, {:error, :no_connection}}
  end

  defp status({:error, %Failure{} = failure}, direction, id) do
    Logger.warning("a #{direction} callback to connection #{id} failed: #{failure.reason}")
    {if(failure.permanent?, do: 404, else: 500), {:error, failure}}
  end
end
