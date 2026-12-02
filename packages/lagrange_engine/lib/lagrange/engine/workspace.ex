defmodule Lagrange.Engine.Workspace do
  @moduledoc """
  Somewhere for a run to work (`engine/FR-442`): the environment's working
  tree and its git history, the run's own scratch directory, the project and
  sandbox it lives in, and the network the sandbox may reach.

  `config :lagrange_engine, Lagrange.Engine, workspace:` names the implementation;
  `resources: [project: ...]` names the project resource the engine's rows
  belong to, read at compile time.
  """
  @moduledoc tier: :extension

  @type root :: String.t()
  @type attribution :: map()
  @type result(value) :: {:ok, value} | {:error, term()}

  @callback workspace_for(tenant_id :: term(), environment_id :: term()) :: result(root())
  @callback ensure_workspace_for(tenant_id :: term(), environment_id :: term()) :: result(root())
  @callback run_path(attribution()) :: result(String.t())
  @callback workspace_path(attribution()) :: result(String.t() | nil)

  @callback git(root(), args :: [String.t()], env :: list()) :: result(String.t())
  @callback pinned(root()) :: list()
  @callback status(root()) :: result(list())
  @callback head(root()) :: result(String.t())
  @callback changed_since(root(), from :: String.t(), to :: String.t()) :: result(list())
  @callback person_paths(root()) :: result([String.t()])
  @callback person_ranges(root(), path :: String.t()) :: result(list())
  @callback platform_author() :: term()

  @callback read(path :: String.t()) :: result(binary())
  @callback write(path :: String.t(), bytes :: iodata(), opts :: keyword()) ::
              :ok | {:error, term()}
  @callback append(path :: String.t(), bytes :: iodata()) :: :ok | {:error, term()}
  @callback ls(path :: String.t()) :: result([String.t()])
  @callback mkdir_p(path :: String.t()) :: :ok | {:error, term()}
  @callback exists?(path :: String.t()) :: boolean()
  @callback rm(path :: String.t()) :: :ok | {:error, term()}
  @callback rm_rf(path :: String.t()) :: {:ok, [String.t()]} | {:error, term(), String.t()}
  @callback run(path :: String.t(), argv :: [String.t()], opts :: keyword()) ::
              result(%{status: integer(), output: binary()})

  @callback fetch_commit(root(), from :: root(), sha :: String.t()) :: result(String.t())
  @callback publish_ref(root(), ref :: String.t(), sha :: String.t()) :: result(String.t())
  @callback checkpoint(root(), author :: term()) :: term()
  @callback keep(root(), ref :: String.t(), sha :: String.t(), subject :: String.t(), term()) ::
              result(term())
  @callback restore(root(), sha :: String.t(), subject :: String.t(), author :: term()) ::
              result(map())

  @callback project(id :: term()) :: result(map())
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

  @resources Application.compile_env(:lagrange_engine, [Lagrange.Engine, :resources], [])

  @doc "The project resource a thread and a project plan belong to."
  @spec project() :: module()
  def project, do: Keyword.get(@resources, :project, Lagrange.Engine.HostProject)

  @doc false
  @spec project_table() :: String.t()
  def project_table, do: Keyword.get(@resources, :project_table, "hosting_projects")

  def workspace_for(tenant_id, environment_id),
    do: call(:workspace_for, [tenant_id, environment_id])

  def ensure_workspace_for(tenant_id, environment_id),
    do: call(:ensure_workspace_for, [tenant_id, environment_id])

  def run_path(attribution), do: call(:run_path, [attribution])
  def workspace_path(attribution), do: call(:workspace_path, [attribution])

  def git(root, args, env \\ []), do: call(:git, [root, args, env])
  def pinned(root), do: call(:pinned, [root])
  def status(root), do: call(:status, [root])
  def head(root), do: call(:head, [root])
  def changed_since(root, from, to \\ "HEAD"), do: call(:changed_since, [root, from, to])
  def person_paths(root), do: call(:person_paths, [root])
  def person_ranges(root, path), do: call(:person_ranges, [root, path])
  def platform_author, do: call(:platform_author, [])

  @doc """
  The file verbs of a workspace or run path, where its files live
  (`sandbox/FR-1558`): the same answers as `File`, through the port.
  """
  def read(path), do: call(:read, [path])
  def write(path, bytes, opts \\ []), do: call(:write, [path, bytes, opts])
  def append(path, bytes), do: call(:append, [path, bytes])
  def ls(path), do: call(:ls, [path])
  def mkdir_p(path), do: call(:mkdir_p, [path])
  def exists?(path), do: call(:exists?, [path])
  def rm(path), do: call(:rm, [path])
  def rm_rf(path), do: call(:rm_rf, [path])

  @doc "Runs `argv` in `path` where its files live: `{:ok, %{status:, output:}}`."
  def run(path, argv, opts \\ []), do: call(:run, [path, argv, opts])

  def fetch_commit(root, from, sha), do: call(:fetch_commit, [root, from, sha])
  def publish_ref(root, ref, sha), do: call(:publish_ref, [root, ref, sha])
  def checkpoint(root, author), do: call(:checkpoint, [root, author])
  def keep(root, ref, sha, subject, author), do: call(:keep, [root, ref, sha, subject, author])
  def restore(root, sha, subject, author), do: call(:restore, [root, sha, subject, author])

  def get_project(id), do: call(:project, [id])
  def create_project(tenant_id, name, opts), do: call(:create_project, [tenant_id, name, opts])
  def create_environment(attrs, opts), do: call(:create_environment, [attrs, opts])
  def list_environments(opts), do: call(:list_environments, [opts])
  def list_installations(project_id, opts), do: call(:list_installations, [project_id, opts])

  def decide_host(host, port), do: call(:decide_host, [host, port])
  def grant_network(attrs, opts), do: call(:grant_network, [attrs, opts])
  def record_host_request(attrs, opts), do: call(:record_host_request, [attrs, opts])
  def open_host_requests(project_id, opts), do: call(:open_host_requests, [project_id, opts])

  def execute_in_sandbox(record, command, opts \\ []),
    do: call(:execute_in_sandbox, [record, command, opts])

  def destroy_sandbox(ref), do: call(:destroy_sandbox, [ref])

  @doc """
  Names the environment and sandbox an admitted run will attach to at its
  start, without holding the environment.
  """
  def reserve_holder(holder, attrs, opts), do: call(:reserve_holder, [holder, attrs, opts])

  @doc "Attaches a run to its environment; refused while another run holds it."
  def attach_holder(holder, attrs, opts), do: call(:attach_holder, [holder, attrs, opts])

  @doc "Records a run's sandbox on its attachment; a run with none records nothing."
  def record_holder_sandbox(holder, attrs, opts),
    do: call(:record_holder_sandbox, [holder, attrs, opts])

  def record_holder_start(holder, attrs, opts),
    do: call(:record_holder_start, [holder, attrs, opts])

  def record_holder_restore(holder, restore, opts),
    do: call(:record_holder_restore, [holder, restore, opts])

  @doc "Detaches a run; `release?: false` keeps its sandbox."
  def detach_holder(holder, opts), do: call(:detach_holder, [holder, opts])

  def holder_attachment(holder, opts), do: call(:holder_attachment, [holder, opts])

  @doc "Writes the attachments of runs from before attachments existed; skips one already written."
  def backfill_holders(rows, opts), do: call(:backfill_holders, [rows, opts])

  @doc """
  Restores the workspace a run's attachment records the start of, keeping
  its attempt; `nil` when none was recorded. `unwind:` takes the added
  migration versions, `restart:` the environment id.
  """
  def restore_holder(holder, opts), do: call(:restore_holder, [holder, opts])
  def live_sandboxes, do: call(:live_sandboxes, [])
  def registries, do: call(:registries, [])

  @doc "Restarts the environment's preview; product-shaped, for the build product's `Lifecycle`."
  def restart_preview(environment_id), do: call(:restart_preview, [environment_id])

  @doc "The migration version a path names; product-shaped, for the build product's `Lifecycle`."
  def migration_version(path), do: call(:migration_version, [path])

  defp call(callback, args), do: Lagrange.Engine.Binding.call(:workspace, callback, args)
end
