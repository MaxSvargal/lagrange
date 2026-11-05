if Mix.env() == :test and Code.ensure_loaded?(Lagrange.Platform.TestSupport.Generators.Tenancy) and
     Code.ensure_loaded?(Lagrange.TestKit.Context) do
  defmodule Lagrange.Engine.Test.Generators do
    @moduledoc """
    Engine fixtures a product's tests build: projects, threads, runs, stages
    and invocations, each stored through the engine's own actions
    (`testing/FR-005`), and the `given:` names `:project`, `:thread` and
    `:run` (`testing/FR-024`).

    A builder handed no scope builds one for a fresh active tenant. A
    project comes from the `:project` context name, so a product whose host
    package registers its own project gets that one.
    """
    @moduledoc tier: :extension

    import Lagrange.Engine.Test.GeneratorRows

    alias Lagrange.Platform.TestSupport.Generators.Tenancy

    @doc """
    A project of the scope's tenant, built by the `:project` context name.
    Takes `scope:`; every other option goes to that builder.
    """
    @spec project(keyword() | map()) :: struct()
    def project(opts \\ []) do
      {scope, opts} = opts |> Map.new() |> Map.pop_lazy(:scope, &Tenancy.new_scope/0)
      {_deps, {module, function}} = Keyword.fetch!(Lagrange.TestKit.Context.names(), :project)
      apply(module, function, [%{scope: scope}, Map.to_list(opts)])
    end

    @doc """
    A conversation on a project, as `Lagrange.Engine.open_thread/4` opens one.
    Takes `scope:`, `project:` or `project_id:` (else builds a project),
    `tenant_id:` and `title:`.
    """
    @spec thread(keyword() | map()) :: Lagrange.Engine.Thread.t()
    def thread(opts \\ []) do
      opts = Map.new(opts)
      scope = opts[:scope] || Tenancy.new_scope()

      project_id =
        case opts do
          %{project_id: project_id} -> project_id
          %{project: %{id: project_id}} -> project_id
          _ -> project(scope: scope).id
        end

      inputs =
        opts
        |> Map.put(:project_id, project_id)
        |> Map.put_new_lazy(:tenant_id, fn -> Lagrange.Scope.tenant_id(scope) end)
        |> Map.put_new_lazy(:title, fn -> "conversation-#{unique()}" end)

      build(
        Lagrange.Engine.Thread,
        :open,
        inputs,
        Map.take(Map.put(opts, :scope, scope), [:scope])
      )
    end

    @doc """
    A run admitted and started.

    Takes `scope:` (else builds one), `thread:` (else builds one through
    `thread/1` with its own options), `instruction:`, `environment_id:`,
    `starting_stage:`, `route:`, a route name or a pipeline name whose first
    unparked route it takes (default the first route declared), and `stage:`, the
    stage it starts at (default the route's starting stage).
    """
    @spec run(keyword() | map()) :: Lagrange.Engine.Run.t()
    def run(opts \\ []) do
      opts = Map.new(opts)
      scope = opts[:scope] || Tenancy.new_scope()

      thread =
        opts[:thread] ||
          opts
          |> Map.take([:project, :project_id, :tenant_id, :title])
          |> Map.put(:scope, scope)
          |> thread()

      run =
        %{
          tenant_id: thread.tenant_id,
          thread_id: thread.id,
          project_id: thread.project_id,
          instruction: Map.get(opts, :instruction, "answer the question"),
          scope_snapshot: %{"tenant_id" => thread.tenant_id}
        }
        |> Map.merge(route_inputs(Map.get_lazy(opts, :route, &first_route/0)))
        |> Map.merge(Map.take(opts, [:starting_stage, :environment_id]))
        |> Lagrange.Engine.admit_run!(scope: scope)

      Lagrange.Engine.start_run!(
        run,
        %{current_stage: Map.get(opts, :stage, run.starting_stage)},
        scope: scope
      )
    end

    defp first_route do
      case Lagrange.Engine.Routes.names() do
        [route | _] -> route
        [] -> raise ArgumentError, "no pipeline declares a route: pass `route:`"
      end
    end

    defp route_inputs(route) do
      if route in Lagrange.Engine.Routes.names() do
        %{route: route}
      else
        [first | _] =
          for({name, start} <- Lagrange.Engine.Pipelines.routes(route), start, do: name)
          |> Enum.sort()

        %{route: first, pipeline: route}
      end
    end

    @doc """
    Moves `run`'s creation to `at`, as if it had been admitted then: its id
    becomes a UUIDv7 of `at`'s millisecond and its `inserted_at` `at`, and
    every row whose foreign key names the run follows it. A run's creation
    time is its id (`engine/FR-435`), so aging only `inserted_at` would not
    move it in a window. Answers the run reloaded.
    """
    @spec created_at(Lagrange.Engine.Run.t(), DateTime.t()) :: Lagrange.Engine.Run.t()
    def created_at(run, %DateTime{} = at) do
      repo = AshPostgres.DataLayer.Info.repo(Lagrange.Engine.Run, :mutate)
      old = Ecto.UUID.dump!(run.id)
      new_id = uuid_v7_at(at)
      new = Ecto.UUID.dump!(new_id)

      {:ok, _} =
        repo.transaction(fn ->
          %{rows: [[row]]} =
            repo.query!("SELECT to_jsonb(r) FROM engine_runs r WHERE id = $1", [old])

          repo.query!("UPDATE engine_runs SET state = 'completed' WHERE id = $1", [old])

          repo.query!(
            """
            INSERT INTO engine_runs
            SELECT (jsonb_populate_record(NULL::engine_runs, $1::jsonb)).*
            """,
            [Map.merge(row, %{"id" => new_id, "inserted_at" => DateTime.to_iso8601(at)})]
          )

          %{rows: references} =
            repo.query!("""
            SELECT c.conrelid::regclass::text, a.attname
            FROM pg_constraint c
            JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY (c.conkey)
            WHERE c.contype = 'f' AND c.confrelid = 'engine_runs'::regclass
            """)

          for [table, column] <- references do
            repo.query!(
              ~s(UPDATE #{table} SET "#{column}" = $1 WHERE "#{column}" = $2),
              [new, old]
            )
          end

          repo.query!("DELETE FROM engine_runs WHERE id = $1", [old])
        end)

      Ash.get!(Lagrange.Engine.Run, new_id, authorize?: false)
    end

    defp uuid_v7_at(at) do
      <<rand_a::12, rand_b::62, _::6>> = :crypto.strong_rand_bytes(10)
      millis = DateTime.to_unix(at, :millisecond)
      Ecto.UUID.cast!(<<millis::48, 7::4, rand_a::12, 2::2, rand_b::62>>)
    end

    @doc """
    A stage opened on `run:` for `role:` (default the run's current stage), at the next
    attempt the run has not used for that role and `pass:`.
    """
    @spec stage(keyword() | map()) :: Lagrange.Engine.Stage.t()
    def stage(opts \\ []) do
      opts = Map.new(opts)
      run = Map.fetch!(opts, :run)
      scope = opts[:scope] || Tenancy.new_scope()
      role = Map.get(opts, :role, run.current_stage || :shout)
      pass = Map.get(opts, :pass)

      attempt =
        run.id
        |> Lagrange.Engine.list_stages_for_run!(scope: scope)
        |> Enum.count(&(&1.role == role and &1.pass == pass))
        |> Kernel.+(1)

      Lagrange.Engine.begin_stage!(
        %{run_id: run.id, role: role, pass: pass, attempt: attempt, input: %{}},
        scope: scope
      )
    end

    @doc """
    A stage opened as `stage/1` opens one, given its `size:` when named, and
    finished `outcome:` (default `:ok`) with its `output:` and `plan:`.
    """
    @spec finished_stage(keyword() | map()) :: Lagrange.Engine.Stage.t()
    def finished_stage(opts \\ []) do
      opts = Map.new(opts)
      scope = opts[:scope] || Tenancy.new_scope()
      stage = stage(Map.put(opts, :scope, scope))

      stage =
        case opts do
          %{size: size} -> Lagrange.Engine.record_stage_size!(stage, size, scope: scope)
          _ -> stage
        end

      Lagrange.Engine.finish_stage!(
        stage,
        Map.get(opts, :outcome, :ok),
        Map.take(opts, [:output, :plan]),
        scope: scope
      )
    end

    @doc """
    One live, reported executor call of `stage:`, as `RecordInvocation` writes
    one. `attrs:` carries its figures; `session:` names its session and
    `resumed?:` marks a call that resumed it, which the row records only as
    the shared session.
    """
    @spec invocation(keyword() | map()) :: Lagrange.Engine.Invocation.t()
    def invocation(opts) do
      opts = Map.new(opts)
      stage = Map.fetch!(opts, :stage)
      attrs = Map.new(Map.get(opts, :attrs, %{}))
      {session, attrs} = Map.pop(attrs, :session)

      Lagrange.Engine.record_invocation!(
        attrs
        |> Map.delete(:resumed?)
        |> Map.merge(%{run_id: stage.run_id, stage_id: stage.id, session_ref: session})
        |> Map.put_new(:executor_id, "test")
        |> Map.put_new(:version, "1")
        |> Map.put_new(:operation, "call")
        |> Map.put_new_lazy(:request_key, fn -> "request-#{unique()}" end)
        |> Map.put_new(:outcome, :ok)
        |> Map.put_new(:reported?, true)
        |> Map.put_new_lazy(:started_at, &DateTime.utc_now/0),
        scope: opts[:scope] || Tenancy.new_scope()
      )
    end

    @doc """
    Runs `tool` as the body of a fresh stage of `run` through
    `Lagrange.Engine.Executors.Tool.perform/4`. Answers the settlement and the
    stage.
    """
    @spec run_tool_stage(Lagrange.Engine.Run.t(), module(), keyword()) :: %{
            settlement: term(),
            stage: Lagrange.Engine.Stage.t()
          }
    def run_tool_stage(run, tool, opts \\ []) do
      scope = Keyword.get(opts, :scope) || Tenancy.new_scope()

      stage =
        stage(run: run, role: Keyword.get(opts, :role, run.current_stage || :shout), scope: scope)

      {:ok, context} = Lagrange.Engine.Roles.Context.new(run, stage, tool)

      %{
        settlement: Lagrange.Engine.Executors.Tool.perform(context, tool, [], %{}),
        stage: stage
      }
    end

    @doc false
    def given_project(%{scope: scope}, option) do
      inputs =
        (option || [])
        |> Map.new()
        |> Map.put_new_lazy(:owner_ref, fn -> Lagrange.Scope.tenant_id(scope) end)
        |> Map.put_new_lazy(:name, fn -> "project-#{unique()}" end)

      build(Lagrange.Platform.Standalone.Project, :create, inputs, %{authorize?: false})
    end

    @doc false
    def given_thread(%{scope: scope, project: project}, option),
      do: thread(Map.merge(Map.new(option || []), %{scope: scope, project: project}))

    @doc false
    def given_run(%{scope: scope, thread: thread}, option),
      do: run(Map.merge(Map.new(option || []), %{scope: scope, thread: thread}))
  end
end
