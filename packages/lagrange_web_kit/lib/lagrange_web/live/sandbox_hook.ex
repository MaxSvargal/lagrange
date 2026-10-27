defmodule LagrangeWeb.Live.SandboxHook do
  @moduledoc """
  Grants a LiveView process access to the connection a browser test checked
  out.

  A connected LiveView runs in its own process, which owns no sandbox
  connection. The ownership metadata arrives in the browser's `User-Agent`
  via `connect_info`, and `Phoenix.Ecto.SQL.Sandbox.allow/2` turns it into an
  allowance for this process, and the process adopts the owner, the test, so
  it reads the test's configuration and ports and ends with it
  (`testing/FR-029`).

  Mounted only when `:sql_sandbox` is configured (`:test` alone). It must run
  before any hook that reads the database, so the product's `Router` prepends it.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Hooks
  import Phoenix.Component, only: [assign_new: 3]
  import Phoenix.LiveView, only: [connected?: 1, get_connect_info: 2]

  def on_mount(:default, _params, _session, socket) do
    socket =
      assign_new(socket, :phoenix_ecto_sandbox, fn ->
        if connected?(socket), do: get_connect_info(socket, :user_agent)
      end)

    Phoenix.Ecto.SQL.Sandbox.allow(
      socket.assigns.phoenix_ecto_sandbox,
      {__MODULE__, :allow, []}
    )

    {:cont, socket}
  end

  @doc """
  Allows `pid` on `owner`'s connection and runs it as `owner`, so the engine
  ports `owner` bound reach it (`engine/FR-445`).
  """
  def allow(repo, owner, pid) do
    Ecto.Adapters.SQL.Sandbox.allow(repo, owner, pid)
    Lagrange.Owner.adopt(owner)
  end
end
