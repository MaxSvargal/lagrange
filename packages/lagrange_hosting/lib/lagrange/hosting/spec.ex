defmodule Lagrange.Hosting.Spec do
  @moduledoc """
  What a sandbox of an environment is: the resource ceilings it runs under,
  the port it serves on, the image it runs and the host directory it is
  opened over. Each is resolved in one place so the registry row and the
  `ExSandbox.Sandbox` handed to the mechanism record the same values.
  """

  @doc """
  The resource ceilings a sandbox of this environment runs under, as the
  mechanism will read them.

  Read from `:lagrange_hosting, :sandbox_limits` at provision time, with a value
  carried on the environment winning over the configured one. Resolved in
  one place because the registry row and the `ExSandbox.Sandbox` handed to
  the mechanism must record the *same* ceilings, rather than two
  independent `Map.get/2` triples that drift the moment either is edited
  alone.

  ⚠️ `ExSandbox.Hardening.Linux` refuses a launch whose cpu, memory or disk
  limit is `nil`, deliberately: it will not start a sandbox under a cap
  nobody chose. The configuration is the seam where an operator does that
  choosing, so `nil` stops being the value that reaches a mechanism.
  """
  @spec limits(map()) :: %{
          cpu_limit: non_neg_integer() | nil,
          memory_limit_mb: non_neg_integer() | nil,
          disk_quota_mb: non_neg_integer() | nil
        }
  def limits(environment) do
    configured = Lagrange.Config.get_env(:lagrange_hosting, :sandbox_limits, %{})

    Map.new([:cpu_limit, :memory_limit_mb, :disk_quota_mb], fn ceiling ->
      {ceiling, Map.get(environment, ceiling) || Map.get(configured, ceiling)}
    end)
  end

  @doc """
  The port an application inside a sandbox of this environment's stack listens
  on, or `nil` when that stack publishes nothing.

  Read from `:lagrange_hosting, :sandbox_service_ports` at provision time and recorded on
  the sandbox, so a mechanism can map it to a host port and a later reader
  learns what the sandbox was opened with rather than what the configuration
  says now.

  A stack with no entry whose registered mechanism is
  `ExSandbox.Mechanism.Docker` or `ExSandbox.Mechanism.Beam` publishes
  `Lagrange.Hosting.FullstackImage.service_port/0`, the port the generated app
  binds; an entry, including one naming `nil`, wins. Any other stack with
  no entry publishes nothing.

  ⚠️ The environment is read for its stack and for nothing else. A
  `service_port` on the environment map is ignored, deliberately: what
  listens inside a sandbox is what the platform put there, so a value
  arriving with a request would be a caller naming the platform's own
  internals. Taking only the stack is the enforcement.
  """
  @spec service_port(map()) :: pos_integer() | nil
  def service_port(environment) do
    stack = Map.get(environment, :target_stack)

    case Map.fetch(Lagrange.Config.get_env(:lagrange_hosting, :sandbox_service_ports, %{}), stack) do
      {:ok, configured} -> configured
      :error -> if publishing_stack?(stack), do: Lagrange.Hosting.FullstackImage.service_port()
    end
  end

  # Without the beam half, production's only stack has no port, so every
  # publish there would be refused at admission.
  defp publishing_stack?(stack) do
    Lagrange.Hosting.Registry.fetch(stack) in [
      {:ok, ExSandbox.Mechanism.Docker},
      {:ok, ExSandbox.Mechanism.Beam},
      {:ok, ExSandbox.Mechanism.Gateway}
    ]
  end

  @doc """
  The image a sandbox for this environment runs, as the mechanism will
  read it.

  `:lagrange_hosting, :sandbox_images` keyed by stack, falling back to the
  environment's own `template_name`. The fallback is why the configuration
  is worth having: `template_name` defaults to the stack's name, so an
  unconfigured `:elixir` environment names the image `elixir` -- a real
  tag, belonging to somebody else.

  A Docker-backed stack with no entry runs
  `Lagrange.Hosting.FullstackImage.image/0` instead of the fallback when the
  environment's `template_name` is absent or just the stack's own name. An
  image the environment names itself is kept.

  A mechanism that does not launch images ignores `template_ref` entirely,
  so configuring one for a stack backed by `ExSandbox.Mechanism.Beam`
  changes nothing rather than breaking it.
  """
  @spec template_ref(map()) :: String.t() | nil
  def template_ref(environment) do
    stack = Map.get(environment, :target_stack)

    case Map.fetch(Lagrange.Config.get_env(:lagrange_hosting, :sandbox_images, %{}), stack) do
      {:ok, configured} when is_binary(configured) ->
        configured

      :error ->
        name = Map.get(environment, :template_name)

        if docker_stack?(stack) and placeholder_name?(name, stack),
          do: Lagrange.Hosting.FullstackImage.image(),
          else: name

      {:ok, _unset} ->
        Map.get(environment, :template_name)
    end
  end

  # ⚠️ An environment that names an image of its own keeps it. The default
  # replaces only a name nobody chose: absent, or the stack's own name, which is
  # what the product writes when the person gives none.
  defp placeholder_name?(name, _stack) when name in [nil, ""], do: true
  defp placeholder_name?(name, stack), do: name == to_string(stack)

  # Keyed on the registered module, not the stack's name: only
  # `ExSandbox.Mechanism.Docker` launches the image these defaults belong to.
  defp docker_stack?(stack) do
    Lagrange.Hosting.Registry.fetch(stack) == {:ok, ExSandbox.Mechanism.Docker}
  end

  @doc """
  The host directory this environment's sandbox is opened over. Derived only:
  `ensure_workspace/2` creates it once placement has claimed its home
  (`sandbox/FR-1558`), so a workspace homed on a remote gateway is never
  first created on the platform host.

  Derived from `Lagrange.Storage.Filesystem.workspace_path/1` -- the same function
  the delegated agent's workspace comes from -- so the directory the agent
  writes into and the directory the container mounts are one directory by
  construction rather than by two callers agreeing. The tenant segment is the
  environment's `owner_ref`, which is the product's tenant id under the name
  `AshSandbox.ProjectTemplate` stores it as.

  ## `nil` is ordinary

  A host with no configured storage root has no workspace to share, and a
  sandbox without one still provisions, starts and is reachable -- it just has
  no shared filesystem. Refusing here would make storage configuration a
  precondition of having a sandbox at all, which it has never been.
  """
  @spec workspace_path(map()) :: String.t() | nil
  def workspace_path(environment) do
    case Lagrange.Storage.Filesystem.workspace_for(
           Map.get(environment, :owner_ref),
           Map.get(environment, :id)
         ) do
      {:ok, path} when is_binary(path) -> path
      _no_workspace -> nil
    end
  end

  @doc """
  Creates the placed `sandbox`'s workspace and its repository where its home
  is, through `Lagrange.Storage.Filesystem.ensure_workspace_for/2`: on the
  remote gateway placement just claimed, else on this host.

  `ExSandbox.Mechanism.Docker` refuses a bind source that does not exist rather
  than creating one, because `docker create` would create it as root and the
  host process sharing those files could then not write to them, so the
  platform that derived the path creates it, after placement and before the
  mechanism opens the sandbox. A sandbox with no workspace needs nothing.
  """
  @spec ensure_workspace(ExSandbox.Sandbox.t(), term()) ::
          {:ok, ExSandbox.Sandbox.t()} | {:error, term()}
  def ensure_workspace(%ExSandbox.Sandbox{workspace_path: nil} = sandbox, _environment_ref),
    do: {:ok, sandbox}

  def ensure_workspace(%ExSandbox.Sandbox{owner_ref: owner_ref} = sandbox, environment_ref) do
    case Lagrange.Storage.Filesystem.ensure_workspace_for(owner_ref, environment_ref) do
      {:ok, path} -> {:ok, %{sandbox | workspace_path: path}}
      {:error, _reason} = error -> error
    end
  end
end
