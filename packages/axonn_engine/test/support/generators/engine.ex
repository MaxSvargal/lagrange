defmodule Axonn.Engine.Test.Generators.Engine do
  @moduledoc "Engine fixtures: threads, runs and stages (`testing/FR-005`)."

  import Axonn.Engine.Test.GeneratorRows

  alias Axonn.Engine.Test.Generators.{Projects, Tenancy}

  @doc """
  A conversation on a project, as `Axonn.Engine.open_thread/4` opens one.
  Takes `scope:`, `project:` or `project_id:` (else builds a project),
  `tenant_id:` and `title:`.
  """
  @spec thread(keyword() | map()) :: Axonn.Engine.Thread.t()
  def thread(opts \\ []) do
    opts = Map.new(opts)
    scope = opts[:scope] || Tenancy.new_scope()

    project_id =
      case opts do
        %{project_id: project_id} -> project_id
        %{project: %{id: project_id}} -> project_id
        _ -> Projects.project(scope: scope).id
      end

    inputs =
      opts
      |> Map.put(:project_id, project_id)
      |> Map.put_new_lazy(:tenant_id, fn -> Axonn.Scope.tenant_id(scope) end)
      |> Map.put_new_lazy(:title, fn -> "conversation-#{unique()}" end)

    build(Axonn.Engine.Thread, :open, inputs, Map.take(Map.put(opts, :scope, scope), [:scope]))
  end

  @doc """
  A run admitted and started at its route's first stage.

  Takes `scope:` (else builds one), `thread:` (else builds one through
  `thread/1` with its own options), `instruction:`, `starting_stage:` and
  `route:`, a route name or a pipeline name whose first route it takes
  (default `:echo`).
  """
  @spec run(keyword() | map()) :: Axonn.Engine.Run.t()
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
      |> Map.merge(route_inputs(Map.get(opts, :route, :echo)))
      |> Map.merge(Map.take(opts, [:starting_stage]))
      |> Axonn.Engine.admit_run!(scope: scope)

    Axonn.Engine.start_run!(run, %{current_stage: run.starting_stage}, scope: scope)
  end

  defp route_inputs(route) do
    if route in Axonn.Engine.Routes.names() do
      %{route: route}
    else
      [first | _] = route |> Axonn.Engine.Pipelines.routes() |> Map.keys() |> Enum.sort()
      %{route: first, pipeline: route}
    end
  end

  @doc """
  Writes `facts` into the run's own columns and nothing else, as a run
  recorded before its facts became artifacts holds them. A column write is
  the only way to reach that state: every action records the artifact.
  """
  @spec legacy_run_columns(Axonn.Engine.Run.t(), map()) :: :ok
  def legacy_run_columns(run, facts) do
    import Ecto.Query, only: [from: 2]

    columns =
      facts
      |> Map.take([:brief, :render, :clients, :items, :shape, :design_request])
      |> Enum.map(fn
        {:render, render} -> {:render, render && to_string(render)}
        {:clients, clients} -> {:clients, Enum.map(clients, &to_string/1)}
        pair -> pair
      end)
      |> then(&[{:briefed_at, DateTime.utc_now()} | &1])

    {1, _rows} =
      Axonn.Platform.TestRepo.update_all(
        from(r in "engine_runs", where: r.id == type(^run.id, Ecto.UUID)),
        set: columns
      )

    :ok
  end

  @doc """
  Moves `run`'s creation to `at`, as if it had been admitted then: its id
  becomes a UUIDv7 of `at`'s millisecond and its `inserted_at` `at`, and
  every row whose foreign key names the run follows it. A run's creation
  time is its id (`agents/FR-435`), so aging only `inserted_at` would not
  move it in a window. Answers the run reloaded.
  """
  @spec created_at(Axonn.Engine.Run.t(), DateTime.t()) :: Axonn.Engine.Run.t()
  def created_at(run, %DateTime{} = at) do
    old = Ecto.UUID.dump!(run.id)
    new_id = uuid_v7_at(at)
    new = Ecto.UUID.dump!(new_id)

    {:ok, _} =
      Axonn.Platform.TestRepo.transaction(fn ->
        %{rows: [[row]]} =
          Axonn.Platform.TestRepo.query!("SELECT to_jsonb(r) FROM engine_runs r WHERE id = $1", [
            old
          ])

        Axonn.Platform.TestRepo.query!(
          "UPDATE engine_runs SET state = 'completed', environment_id = NULL WHERE id = $1",
          [old]
        )

        Axonn.Platform.TestRepo.query!(
          """
          INSERT INTO engine_runs
          SELECT (jsonb_populate_record(NULL::engine_runs, $1::jsonb)).*
          """,
          [Map.merge(row, %{"id" => new_id, "inserted_at" => DateTime.to_iso8601(at)})]
        )

        %{rows: references} =
          Axonn.Platform.TestRepo.query!("""
          SELECT c.conrelid::regclass::text, a.attname
          FROM pg_constraint c
          JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY (c.conkey)
          WHERE c.contype = 'f' AND c.confrelid = 'engine_runs'::regclass
          """)

        for [table, column] <- references do
          Axonn.Platform.TestRepo.query!(
            ~s(UPDATE #{table} SET "#{column}" = $1 WHERE "#{column}" = $2),
            [new, old]
          )
        end

        Axonn.Platform.TestRepo.query!("DELETE FROM engine_runs WHERE id = $1", [old])
      end)

    Ash.get!(Axonn.Engine.Run, new_id, authorize?: false)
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
  @spec stage(keyword() | map()) :: Axonn.Engine.Stage.t()
  def stage(opts \\ []) do
    opts = Map.new(opts)
    run = Map.fetch!(opts, :run)
    scope = opts[:scope] || Tenancy.new_scope()
    role = Map.get(opts, :role, run.current_stage || :shout)
    pass = Map.get(opts, :pass)

    attempt =
      run.id
      |> Axonn.Engine.list_stages_for_run!(scope: scope)
      |> Enum.count(&(&1.role == role and &1.pass == pass))
      |> Kernel.+(1)

    Axonn.Engine.begin_stage!(
      %{run_id: run.id, role: role, pass: pass, attempt: attempt, input: %{}},
      scope: scope
    )
  end

  @doc """
  A stage opened as `stage/1` opens one, given its `size:` when named, and
  finished `outcome:` (default `:ok`) with its `output:` and `plan:`.
  """
  @spec finished_stage(keyword() | map()) :: Axonn.Engine.Stage.t()
  def finished_stage(opts \\ []) do
    opts = Map.new(opts)
    scope = opts[:scope] || Tenancy.new_scope()
    stage = stage(Map.put(opts, :scope, scope))

    stage =
      case opts do
        %{size: size} -> Axonn.Engine.record_stage_size!(stage, size, scope: scope)
        _ -> stage
      end

    Axonn.Engine.finish_stage!(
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
  @spec invocation(keyword() | map()) :: Axonn.Engine.Invocation.t()
  def invocation(opts) do
    opts = Map.new(opts)
    stage = Map.fetch!(opts, :stage)
    attrs = Map.new(Map.get(opts, :attrs, %{}))
    {session, attrs} = Map.pop(attrs, :session)

    Axonn.Engine.record_invocation!(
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
  `Axonn.Engine.Executors.Tool.perform/4`. Answers the settlement and the
  stage.
  """
  @spec run_tool_stage(Axonn.Engine.Run.t(), module(), keyword()) :: %{
          settlement: term(),
          stage: Axonn.Engine.Stage.t()
        }
  def run_tool_stage(run, tool, opts \\ []) do
    scope = Keyword.get(opts, :scope) || Tenancy.new_scope()

    stage =
      stage(run: run, role: Keyword.get(opts, :role, run.current_stage || :shout), scope: scope)

    {:ok, context} = Axonn.Engine.Roles.Context.new(run, stage, tool)

    %{
      settlement: Axonn.Engine.Executors.Tool.perform(context, tool, [], %{}),
      stage: stage
    }
  end
end
