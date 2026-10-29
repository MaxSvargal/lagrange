defmodule Lagrange.Storage.Filesystem do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Where one run's files live on this host (`022` FR-005).

  ## What this is, and what it deliberately is not

  The object store waits; `022`-FR-005's interface is implemented over the
  local filesystem. This module is the **first slice of that
  adapter and only the first slice**: it derives paths. The signed-URL upload,
  the download and the offboarding delete that FR-005 also names are **not**
  here, and nothing in this file should be read as claiming them.

  The delegated CLI's per-run home is `<configured root>/<tenant_id>/<run_id>`,
  and this adapter owns the derivation. The delegated CLI launch is its first caller.

  ## ⚠️ The tenant is a path segment, not an argument

  `Cli.Launch.port_options/3` raises without a
  `:storage_path` because a call with no options would otherwise **read another
  tenant's file** (see `require_storage_path!/1` there). A convention that
  every caller passes the right tenant is the same defect with a comment on it.
  So the path is *derived* from the attribution the metering seam already
  carries, and a caller has no way to hand in a path of its own — the driver
  refuses one outright.

  ## ⚠️ Absent by default, and the refusal is the feature

  `root/0` is unset unless a deployment says otherwise, exactly like
  `sandbox_mechanisms`. A default of
  `System.tmp_dir!()` would make `028`-FR-011 appear to work on a host that is
  segmenting nothing, which is the shape `015`'s refusals exist to prevent: the
  boundary looks present at every layer that does not attempt a breach.

  A relative root is refused for the same reason. It would resolve against the
  BEAM's own working directory — the deployment root holding the database,
  billing and model credentials that `013` describes — which is precisely the
  directory the child is confined away from.

  ## Cleanup is not decided here

  Nothing removes a run's files. When they are removed is an open retention
  question; this module does not answer it.
  """

  @doc """
  The configured root every tenant's storage hangs off, or `nil`.

  `nil` is the honest answer on a host that has not been told where tenant
  files live, and `run_path/1` turns it into a named refusal rather than a
  guess.
  """
  @spec root() :: String.t() | nil
  def root do
    Lagrange.Config.moved_env(:lagrange_storage, __MODULE__, [])
    |> Keyword.get(:root)
  end

  @doc """
  The directory one run's files live in: `<root>/<tenant_ref>/<run_ref>`.

  Takes the engine's delegated attribution map — the same
  three facts the consumption is keyed on — so the tenant cannot be omitted or
  substituted by a caller.

  Returns one of:

    * `{:ok, path}`
    * `{:error, :storage_root_not_configured}`
    * `{:error, {:storage_root_not_absolute, root}}`
    * `{:error, {:unsafe_storage_segment, :tenant_ref | :run_ref}}`
    * `{:error, {:attribution_incomplete, [atom()]}}`

  ⚠️ `:unsafe_storage_segment` names the **field** and never the value. A
  segment that failed validation is attacker-shaped by definition, and this
  repository's rule at every other boundary (`checked_env_pair!/1` in
  `DelegatedCli`) is that the error names the key and withholds what was in it.

  ⚠️ It does not create the directory. The CLI launch
  does that on the launch path, and a path resolver that also had a filesystem
  effect could not be called to *ask* where a run's files are.
  """
  @spec run_path(map()) ::
          {:ok, String.t()}
          | {:error,
             :storage_root_not_configured
             | {:storage_root_not_absolute, String.t()}
             | {:unsafe_storage_segment, atom()}
             | {:attribution_incomplete, [atom()]}}
  def run_path(%{tenant_ref: tenant_ref, run_ref: run_ref}) do
    with {:ok, root} <- configured_root(),
         {:ok, tenant} <- segment(tenant_ref, :tenant_ref),
         {:ok, run} <- segment(run_ref, :run_ref) do
      {:ok, Path.join([root, tenant, run])}
    end
  end

  def run_path(attribution) when is_map(attribution) do
    {:error, {:attribution_incomplete, [:tenant_ref, :run_ref] -- Map.keys(attribution)}}
  end

  @doc """
  The directory an environment's project files live in:
  `<root>/<tenant_ref>/workspaces/<environment_ref>`.

  Derived beside `run_path/1` and by the same rules, for the same reason: a
  tenant is a path segment rather than an argument, so a caller cannot hand in a
  path of its own.

  ## ⚠️ Why this is not `run_path/1`

  A run's directory is scratch that belongs to one invocation. A **workspace**
  is the project's files, and it outlives every run that touches it -- that is
  the whole of what makes it useful: an agent's edit is visible to the thing
  that builds it, and to the next run. Deriving one from `run_ref` would give
  every invocation an empty directory and reproduce, one layer up, the failure
  this path exists to end.

  ## ⚠️ `workspaces/` is an interposed literal, and it is load-bearing

  `run_path/1` yields `<root>/<tenant>/<run_ref>`. Without the literal segment a
  workspace would be `<root>/<tenant>/<environment_ref>` -- two different kinds
  of thing in one namespace, distinguished only by which id space a UUID came
  from. Nothing enforces that they cannot collide, and the failure if they ever
  did would be a run writing scratch into a project's files.

  Returns one of:

    * `{:ok, path}`
    * `{:ok, nil}` -- for `environment_ref: :none` only. See below.
    * `{:error, :environment_missing}` -- the run carries no environment, so
      there is no workspace to derive. Named rather than defaulted: the caller
      is expected to refuse the invocation, not to invent a directory.

  ## ⚠️ `:none` is not `nil`, and the difference is the whole refusal

  `nil` is a run that *should* have an environment and does not: the caller
  refuses the invocation by name. `:none` is an invocation with no environment
  **concept** -- the design CLI generates a variant for a tenant, not
  for a project, so there are no project files for it to work in and never
  were. It gets no workspace and keeps the storage path as its working
  directory, which is exactly what it had before workspaces existed.

  It says `:none` rather than omitting the key on purpose. An omitted key is
  how a *run* attribution would quietly lose its workspace and start the agent
  in empty scratch, so the missing-key clause below stays a refusal.
    * the same root and segment refusals `run_path/1` returns.
  """
  @spec workspace_path(map()) ::
          {:ok, String.t() | nil}
          | {:error,
             :environment_missing
             | :storage_root_not_configured
             | {:storage_root_not_absolute, String.t()}
             | {:unsafe_storage_segment, atom()}
             | {:attribution_incomplete, [atom()]}}
  def workspace_path(%{environment_ref: :none}), do: {:ok, nil}

  def workspace_path(%{environment_ref: nil}), do: {:error, :environment_missing}

  def workspace_path(%{tenant_ref: tenant_ref, environment_ref: environment_ref}) do
    with {:ok, root} <- configured_root(),
         {:ok, tenant} <- segment(tenant_ref, :tenant_ref),
         {:ok, environment} <- segment(environment_ref, :environment_ref) do
      {:ok, Path.join([root, tenant, "workspaces", environment])}
    end
  end

  def workspace_path(attribution) when is_map(attribution) do
    {:error, {:attribution_incomplete, [:tenant_ref, :environment_ref] -- Map.keys(attribution)}}
  end

  @doc """
  The workspace directory for an attribution, created and under version
  control: resolve, `mkdir_p`, `Lagrange.Storage.Workspace.Session.ensure/1`.

  This is the one door into a workspace.
  Every caller that needs project files on disk comes through here, so there is
  no path by which a workspace exists without a repository behind it -- and
  `Session.checkpoint/2` can be called on any workspace the platform has,
  rather than on the subset that happened to be created by the code that also
  remembered to initialize one.

  Returns one of:

    * `{:ok, path}`
    * `{:ok, nil}` -- `environment_ref: :none`, an invocation with no
      environment concept. It has no workspace, and never had one.
    * `{:error, {:storage_unavailable, message}}` -- the directory could not be
      created. ⚠️ An unwritable or missing root is a **deployment fact, not a
      crash**: `File.mkdir_p!/1`'s `File.Error` is caught here so a caller gets
      a refusal it can report, once here rather than in each caller.
    * every refusal `workspace_path/1` returns, and every refusal
      `Lagrange.Storage.Repository.ensure/1` returns -- a host without git
      included. ⚠️ Reached through `Lagrange.Storage.Workspace.Session`, which is
      the only caller of `Repository`'s writers; the refusals are
      `Repository`'s own and are named as such.
  """
  @spec ensure_workspace(map()) ::
          {:ok, String.t() | nil}
          | {:error,
             {:storage_unavailable, String.t()}
             | :environment_missing
             | :storage_root_not_configured
             | {:storage_root_not_absolute, String.t()}
             | {:unsafe_storage_segment, atom()}
             | {:attribution_incomplete, [atom()]}
             | Lagrange.Storage.Repository.unavailable()
             | Lagrange.Storage.Repository.failure()
             | {:error, Lagrange.Storage.Confinement.refusal()}}
  def ensure_workspace(attribution) when is_map(attribution) do
    with {:ok, path} when is_binary(path) <- workspace_path(attribution),
         :ok <- create(path),
         {:ok, ^path} <- Lagrange.Storage.Workspace.Session.ensure(path) do
      {:ok, path}
    end
  end

  @doc """
  `workspace_path/1` for a tenant id and an environment id.

  Ids rather than an environment or a run, because this module must not name
  a hosted environment or a run: each caller reads
  its own struct's fields and hands them here.
  """
  @spec workspace_for(term(), term()) :: {:ok, String.t() | nil} | {:error, term()}
  def workspace_for(tenant_id, environment_id),
    do: workspace_path(%{tenant_ref: tenant_id, environment_ref: environment_id})

  @doc "`ensure_workspace/1` for a tenant id and an environment id; see `workspace_for/2`."
  @spec ensure_workspace_for(term(), term()) :: {:ok, String.t() | nil} | {:error, term()}
  def ensure_workspace_for(tenant_id, environment_id),
    do: ensure_workspace(%{tenant_ref: tenant_id, environment_ref: environment_id})

  # ⚠️ `mkdir_p!` and a rescue rather than `mkdir_p`: the bang form's message
  # names *which* path and *why*, and a bare `{:error, :eacces}` names neither,
  # leaving an operator nothing to act on.
  defp create(path) do
    File.mkdir_p!(path)
    :ok
  rescue
    error in File.Error -> {:error, {:storage_unavailable, Exception.message(error)}}
  end

  @doc """
  The directory the platform keeps one run's planning in:
  `<root>/<tenant_ref>/planning/<run_ref>`, the planner's dossier.

  ⚠️ **Outside every directory an agent is confined to**, and that is the
  point of it. A role agent is permitted its run directory
  (`run_path/1`, `<root>/<tenant>/<run_ref>`) and, through its grants, its
  workspace (`<root>/<tenant>/workspaces/<env>`). The dossier is not in
  `run_path/1`'s `planning/`, because that would put a file this node reads
  back with `:erlang.binary_to_term/2` inside a directory an agent can write
  (`apps/axonn/SOBELOW-SKIPS.md` row 28). Here no agent's permit reaches it.

  `planning/` is an interposed literal for `workspace_path/1`'s reason: without
  it a run's planning would share a namespace with every run's scratch.

  Returns `{:ok, path}` or the same root and segment refusals `run_path/1`
  returns. It does not create the directory.
  """
  @spec planning_path(map()) ::
          {:ok, String.t()}
          | {:error,
             :storage_root_not_configured
             | {:storage_root_not_absolute, String.t()}
             | {:unsafe_storage_segment, atom()}
             | {:attribution_incomplete, [atom()]}}
  def planning_path(%{tenant_ref: tenant_ref, run_ref: run_ref}) do
    with {:ok, root} <- configured_root(),
         {:ok, tenant} <- segment(tenant_ref, :tenant_ref),
         {:ok, run} <- segment(run_ref, :run_ref) do
      {:ok, Path.join([root, tenant, "planning", run])}
    end
  end

  def planning_path(attribution) when is_map(attribution) do
    {:error, {:attribution_incomplete, [:tenant_ref, :run_ref] -- Map.keys(attribution)}}
  end

  @doc """
  Removes `<root>/<tenant_id>/` and everything under it (`tenancy/FR-015`).

  `:ok` when the directory is absent or no root is configured: nothing can
  have been written there.
  """
  @spec remove_tenant(term()) ::
          :ok | {:error, {:unsafe_storage_segment, :tenant_ref} | {:remove_failed, File.posix()}}
  def remove_tenant(tenant_id) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_ref) do
      case configured_root() do
        {:ok, root} ->
          case File.rm_rf(Path.join(root, tenant)) do
            {:ok, _removed} -> :ok
            {:error, reason, _path} -> {:error, {:remove_failed, reason}}
          end

        {:error, _not_configured} ->
          :ok
      end
    end
  end

  defp configured_root do
    case root() do
      nil ->
        {:error, :storage_root_not_configured}

      "" ->
        {:error, :storage_root_not_configured}

      root when is_binary(root) ->
        if Path.type(root) == :absolute,
          do: {:ok, root},
          else: {:error, {:storage_root_not_absolute, root}}

      other ->
        {:error, {:storage_root_not_absolute, inspect(other)}}
    end
  end

  # ⚠️ A whole segment, checked as one. `Path.join/1` accepts `"../other-tenant"`
  # and lands above the tenant's directory; confinement would then be built
  # correctly around the wrong place.
  defp segment(value, field) when is_binary(value) do
    cond do
      value == "" -> {:error, {:unsafe_storage_segment, field}}
      value in [".", ".."] -> {:error, {:unsafe_storage_segment, field}}
      String.contains?(value, ["/", "\\", <<0>>]) -> {:error, {:unsafe_storage_segment, field}}
      Path.type(value) != :relative -> {:error, {:unsafe_storage_segment, field}}
      true -> {:ok, value}
    end
  end

  defp segment(_value, field), do: {:error, {:unsafe_storage_segment, field}}
end
