defmodule Lagrange.Platform.Ports.Hosting do
  @moduledoc """
  The hosting half of `Lagrange.Engine.Workspace` a product supplies as
  `hooks: [hosting: module]` (`platform/FR-053`): projects, environments,
  sandboxes, network grants and the attachments of the runs that hold them.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]
  @moduledoc tier: :extension

  @type result(value) :: {:ok, value} | {:error, term()}

  @callback create_project(tenant_id :: term(), name :: String.t(), opts :: keyword()) ::
              result(map())
  @callback create_environment(attrs :: map(), opts :: keyword()) :: result(map())
  @callback list_environments(opts :: keyword()) :: result([map()])
  @callback list_installations(project_id :: term(), opts :: keyword()) :: result([map()])

  @callback decide_host(host :: String.t(), port :: pos_integer()) :: term()
  @callback grant_network(attrs :: map(), opts :: keyword()) :: result(term())
  @callback record_host_request(attrs :: map(), opts :: keyword()) :: result(term())
  @callback open_host_requests(project_id :: term(), opts :: keyword()) :: result([map()])

  @callback execute_in_sandbox(record :: term(), command :: {String.t(), [String.t()]}, keyword()) ::
              result(map())
  @callback destroy_sandbox(ref :: term()) :: term()

  @callback reserve_holder(holder :: term(), attrs :: map(), opts :: keyword()) :: result(term())
  @callback attach_holder(holder :: term(), attrs :: map(), opts :: keyword()) :: result(term())
  @callback record_holder_sandbox(holder :: term(), attrs :: map(), opts :: keyword()) ::
              result(term())
  @callback record_holder_start(holder :: term(), attrs :: map(), opts :: keyword()) ::
              result(term())
  @callback record_holder_restore(holder :: term(), restore :: map(), opts :: keyword()) ::
              result(term())
  @callback detach_holder(holder :: term(), opts :: keyword()) :: result(term())
  @callback holder_attachment(holder :: term(), opts :: keyword()) :: result(map() | nil)
  @callback backfill_holders(rows :: [map()], opts :: keyword()) :: result(non_neg_integer())
  @callback restore_holder(holder :: term(), opts :: keyword()) :: map() | nil
  @callback live_sandboxes() :: [map()]
  @callback registries() :: [{atom(), atom()}]

  @callback restart_preview(environment_id :: term()) :: term()
  @callback migration_version(path :: String.t()) :: result(String.t())
end
