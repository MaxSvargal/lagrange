if Mix.env() == :test do
  defmodule Lagrange.Hosting.Test.Generators do
    @moduledoc """
    Hosting fixtures a product's tests build: projects, environments,
    artifacts and deployments, each stored through the resource's own action
    (`testing/FR-005`), and the `given:` names `:project`, `:environment` and
    `:deployment` (`testing/FR-024`).

    Actor, in order: `scope:`, else `actor:`, else `authorize?: false`. A
    builder handed neither a scope nor the row it hangs off builds those from
    a fresh active tenant.
    """
    @moduledoc tier: :extension

    import Lagrange.Engine.Test.GeneratorRows

    alias Lagrange.Platform.TestSupport.Generators.Tenancy

    @mib 1024 * 1024

    @doc """
    A sandbox project. Takes `scope:` (the owner and the actor), or
    `owner_ref:` (then `authorize?: false`), and `name:`.
    """
    @spec project(keyword() | map()) :: Lagrange.Hosting.Project.t()
    def project(opts \\ []) do
      opts = Map.new(opts)
      scope = opts[:scope] || if(!Map.has_key?(opts, :owner_ref), do: Tenancy.new_scope())

      inputs =
        opts
        |> Map.put_new_lazy(:owner_ref, fn -> Lagrange.Scope.tenant_id(scope) end)
        |> Map.put_new_lazy(:name, fn -> "project-#{unique()}" end)

      build(Lagrange.Hosting.Project, :create, inputs, actor(Map.put(opts, :scope, scope)))
    end

    @doc """
    A sandbox environment. `target_stack` defaults to the registry's derived
    stack, installing `Lagrange.Hosting.Test.Mechanism` when none is
    registered, and `template_name` to that stack's name. Takes `project:` or
    `project_id:` (else builds a project) and `scope:`. `proven: true`
    records a passed proof, as a completed run's check does.
    """
    @spec environment(keyword() | map()) :: Lagrange.Hosting.Environment.t()
    def environment(opts \\ []) do
      {proven?, opts} = opts |> Map.new() |> Map.pop(:proven, false)
      environment = create_environment(opts)

      if proven?,
        do:
          Ash.update!(environment, %{commit_sha: "proven", tree_sha: "proven"},
            action: :record_proof,
            authorize?: false
          ),
        else: environment
    end

    defp create_environment(opts) do
      scope =
        opts[:scope] ||
          if(!Map.has_key?(opts, :project) and !Map.has_key?(opts, :project_id),
            do: Tenancy.new_scope()
          )

      opts = if scope, do: Map.put(opts, :scope, scope), else: opts

      project_id =
        case opts do
          %{project_id: project_id} -> project_id
          %{project: %{id: project_id}} -> project_id
          _ -> project(scope: scope).id
        end

      target_stack = Map.get_lazy(opts, :target_stack, &derived_stack/0)

      inputs =
        opts
        |> Map.put(:project_id, project_id)
        |> Map.put(:target_stack, target_stack)
        |> Map.put_new_lazy(:name, fn -> "env-#{unique()}" end)
        |> Map.put_new(:template_name, to_string(target_stack))

      build(Lagrange.Hosting.Environment, :create, inputs, actor(opts))
    end

    @doc """
    A built artifact. Takes `environment:` (else builds one) or
    `source_environment_ref:` with `project_ref:`, and `scope:` or `actor:`.
    """
    @spec artifact(keyword() | map()) :: Lagrange.Hosting.Artifact.t()
    def artifact(opts \\ []) do
      opts = opts |> Map.new() |> scoped_unless_actor([:environment, :source_environment_ref])

      environment =
        opts[:environment] ||
          if(!Map.has_key?(opts, :source_environment_ref),
            do: environment(Map.take(opts, [:scope]))
          )

      inputs =
        opts
        |> put_new_from(:source_environment_ref, environment, & &1.id)
        |> put_new_from(:project_ref, environment, & &1.project_id)
        |> put_new_from(:owner_ref, environment, & &1.owner_ref)
        |> Map.put_new_lazy(:commit_sha, &sha/0)
        |> Map.put_new_lazy(:tree_sha, &sha/0)
        |> Map.put_new(:migration_versions, [])

      build(Lagrange.Hosting.Artifact, :build, inputs, actor(opts))
    end

    @doc """
    A deployment at `:admitted`. Takes `environment:` or `environment_ref:`,
    `artifact:` or `artifact_ref:`, and `scope:` or `actor:`.
    """
    @spec deployment(keyword() | map()) :: Lagrange.Hosting.Deployment.t()
    def deployment(opts \\ []) do
      opts = opts |> Map.new() |> scoped_unless_actor([:environment, :environment_ref])

      environment =
        opts[:environment] ||
          if(!Map.has_key?(opts, :environment_ref), do: environment(Map.take(opts, [:scope])))

      artifact =
        opts[:artifact] ||
          if(!Map.has_key?(opts, :artifact_ref),
            do: artifact(Map.merge(Map.take(opts, [:scope, :actor]), %{environment: environment}))
          )

      inputs =
        opts
        |> put_new_from(:environment_ref, environment, & &1.id)
        |> put_new_from(:owner_ref, environment, & &1.owner_ref)
        |> put_new_from(:artifact_ref, artifact, & &1.id)
        |> Map.put_new(:tier, :reload)
        |> Map.put_new(:tier_reason, "a test fixture's deployment")

      build(Lagrange.Hosting.Deployment, :admit, inputs, actor(opts))
    end

    @doc "Makes `holder_ref`'s pending sandbox release due now and answers the attachment."
    @spec expire_release_retry(Ecto.UUID.t()) :: Lagrange.Hosting.Attachment.t()
    def expire_release_retry(holder_ref) do
      {:ok, attachment} = Lagrange.Hosting.Attachments.expire_release_retry(holder_ref)
      attachment
    end

    @doc """
    Writes a sandbox slice in `dir` whose memory limit is `max_mb` and points
    the calling test's slice configuration at it. Answers `dir`.
    """
    @spec slice(Path.t(), pos_integer()) :: Path.t()
    def slice(dir, max_mb) do
      File.mkdir_p!(dir)
      File.write!(Path.join(dir, "memory.current"), "#{100 * @mib}\n")
      File.write!(Path.join(dir, "memory.max"), "#{max_mb * @mib}\n")

      LagrangeTestKit.Config.with_config(:lagrange_hosting, [
        {Lagrange.Hosting.Beam.Slice, path: dir}
      ])

      dir
    end

    @doc """
    Provisions and starts a sandbox for `environment` and answers its record;
    the sandbox is destroyed when the test exits. `opts` go to
    `Lagrange.Hosting.Provision.run/2`.
    """
    @spec running_sandbox(map(), keyword()) :: struct()
    def running_sandbox(environment, opts \\ []) do
      {:ok, record} = Lagrange.Hosting.Provision.run(environment, opts)
      destroy_on_exit(record)
      {:ok, running} = Lagrange.Hosting.Lifecycle.start_sandbox(record)
      running
    end

    defp destroy_on_exit(record) do
      repo = Lagrange.Platform.Config.repo()
      {:ok, keeper} = Agent.start(fn -> :ok end)
      Ecto.Adapters.SQL.Sandbox.allow(repo, self(), keeper)

      LagrangeTestKit.Config.on_exit(fn ->
        Ecto.Adapters.SQL.Sandbox.allow(repo, keeper, self())

        try do
          Lagrange.Hosting.destroy_sandbox(record)
        after
          Agent.stop(keeper)
        end
      end)
    end

    @doc false
    def given_project(%{scope: scope}, option),
      do: project(Map.put(Map.new(option || []), :scope, scope))

    @doc false
    def given_environment(%{scope: scope, project: project}, option),
      do: environment(Map.merge(Map.new(option || []), %{scope: scope, project: project}))

    @steps %{
      nil: [],
      building: [:building],
      live: [:building, :migrating, :applying, :smoking, :live],
      failed: [:proving, :attach_failure, :failed]
    }

    @doc false
    def given_deployment(%{scope: scope, environment: environment}, state) do
      deployment = deployment(scope: scope, environment: environment)
      actor = Lagrange.Hosting.Actor.build(scope)

      Enum.reduce(Map.fetch!(@steps, state), deployment, fn
        :attach_failure, acc ->
          Ash.update!(acc, %{failure_phase: :prove, failure_output: "the fixture proof failed"},
            action: :attach_failure,
            actor: actor
          )

        to, acc ->
          Ash.update!(acc, %{to: to}, action: :advance, actor: actor)
      end)
    end

    defp actor(%{scope: %Lagrange.Scope{} = scope}),
      do: %{actor: Lagrange.Hosting.Actor.build(scope)}

    defp actor(%{actor: actor}), do: %{actor: actor}
    defp actor(_opts), do: %{authorize?: false}

    defp scoped_unless_actor(opts, row_keys) do
      if Map.has_key?(opts, :scope) or Map.has_key?(opts, :actor) or
           Enum.any?(row_keys, &Map.has_key?(opts, &1)) do
        opts
      else
        Map.put(opts, :scope, Tenancy.new_scope())
      end
    end

    defp derived_stack do
      case Lagrange.Hosting.Registry.derive_stack() do
        {:ok, stack} ->
          stack

        {:error, :no_registered_stack} ->
          Lagrange.Hosting.Test.Mechanism.install()

        {:error, {:ambiguous_stack, stacks}} ->
          raise ArgumentError,
                "stacks #{Enum.map_join(stacks, ", ", &inspect/1)} are registered and none is named: pass `target_stack:`"
      end
    end
  end
end
