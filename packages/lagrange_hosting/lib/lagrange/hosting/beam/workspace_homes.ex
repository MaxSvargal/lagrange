defmodule Lagrange.Hosting.Beam.WorkspaceHomes do
  @moduledoc """
  The home lookup `Lagrange.Storage.Backend` is configured with
  (`sandbox/FR-1558`): a workspace with no `Lagrange.Hosting.Beam.WorkspaceHome`
  row, or homed on the platform host's gateway, is local; one homed on a
  remote gateway is reached over that gateway's workspace link once that
  gateway's workspace service has answered (`Links.workspace_service?/1`).
  Until then the gateway reaches the workspace on this host's disk, as an
  NFS-shared gateway does.

      config :lagrange_storage, Lagrange.Storage.Backend,
        homes: Lagrange.Hosting.Beam.WorkspaceHomes
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.WorkspaceHome

  @doc "`nil` for a workspace on this host, `{:gateway, __MODULE__, gateway_id}` for a remote home."
  @spec home(String.t()) :: nil | {:gateway, module(), String.t()}
  def home(workspace_key) do
    case home_row(workspace_key) do
      %WorkspaceHome{gateway: %{launch_target: target, id: id}} when is_binary(target) ->
        if Links.workspace_service?(id), do: {:gateway, __MODULE__, id}

      _local ->
        nil
    end
  end

  @doc "The workspace row of `workspace_key` with its gateway, or `nil`."
  @spec home_row(String.t()) :: WorkspaceHome.t() | nil
  def home_row(workspace_key) do
    WorkspaceHome
    |> Ash.Query.for_read(:for_workspace, %{workspace: workspace_key}, actor: Actor.platform())
    |> Ash.Query.load(:gateway)
    |> Ash.read_one!()
  end

  @doc "Whether the workspace service behind `transport`'s `ref` answers a request."
  @spec served?(module(), term()) :: boolean()
  def served?(transport \\ __MODULE__, ref) do
    request = {:lstat, Lagrange.Storage.Filesystem.root() || "/", ""}

    not match?(
      {:error, {:workspace_unreachable, _reason}},
      Lagrange.Storage.Backend.Gateway.call({transport, ref}, request)
    )
  end

  @doc false
  def socket(gateway_id), do: Links.workspace_socket(gateway_id)
end
