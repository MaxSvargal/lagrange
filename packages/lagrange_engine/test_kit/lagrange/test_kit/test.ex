if Mix.env() == :test do
  defmodule Lagrange.Engine.Test do
    @moduledoc """
    The engine's test kit (`engine/FR-445`-`FR-447`, `testing/FR-040`): binds
    a port for the test, scripts a role's model replies, and drives a run of
    any pipeline in the test's process to its end or its first open gate, on a
    fake engine clock unless the test owns the clock or asks for the real one.
    """
    @moduledoc tier: :extension

    import Ecto.Query, only: [from: 2]

    require Logger

    alias Lagrange.Engine
    alias Lagrange.Engine.Check
    alias Lagrange.Engine.Checks
    alias Lagrange.Engine.Clock
    alias Lagrange.Engine.Executor
    alias Lagrange.Engine.Flow.Runner
    alias Lagrange.Engine.Gates
    alias Lagrange.Engine.Key
    alias Lagrange.Engine.Pipeline
    alias Lagrange.Engine.Pipeline.Info
    alias Lagrange.Engine.Pipelines
    alias Lagrange.Engine.Port.AgentRuns
    alias Lagrange.Engine.Reuse
    alias Lagrange.Engine.Roles.Context
    alias Lagrange.Engine.Roles.Role
    alias Lagrange.Engine.Roles.Base
    alias Lagrange.Engine.Roles.Reply
    alias Lagrange.Engine.Routes
    alias Lagrange.Engine.Run
    alias Lagrange.Engine.StageExecution
    alias Lagrange.Engine.StageSettlement
    alias Lagrange.Engine.Test.Report
    alias Lagrange.Engine.Workers.StageWorker

    @ports %{
      Lagrange.Engine.Harness => :harness,
      Lagrange.Engine.Models => :models,
      Lagrange.Engine.Store => :store,
      Lagrange.Engine.Workspace => :workspace,
      Lagrange.Engine.Tenants => :tenants,
      Lagrange.Engine.Meter => :meter
    }

    @fakes %{
      harness: Lagrange.Engine.Harness.Fake,
      models: Lagrange.Engine.Models.Fake,
      store: Lagrange.Engine.Store.Fake,
      workspace: Lagrange.Engine.Workspace.Fake,
      tenants: Lagrange.Engine.Tenants.Fake,
      meter: Lagrange.Engine.Meter.Fake
    }

    @drain_rounds 50
    @waiter_timeout_ms 30_000
    @slot_wait_ms 25
    @queues [:stages, :run_reconcile, :experiments]
    @clock {__MODULE__, :clock}
    @advanced {__MODULE__, :advanced}

    @doc """
    Imports the kit. `real_clock: true` settles each drive on wall time; by
    default a drive binds a fake engine clock and advances it to the next
    scheduled job (`testing/FR-040`).
    """
    defmacro __using__(opts) do
      real_clock =
        if Keyword.get(opts, :real_clock, false) do
          quote do
            setup do
              Process.put({Lagrange.Engine.Test, :clock}, :real)
              :ok
            end
          end
        end

      quote do
        import Lagrange.Engine.Test
        unquote(real_clock)
      end
    end

    @doc false
    @spec fakes() :: %{Lagrange.Engine.Binding.key() => module()}
    def fakes, do: @fakes

    @doc """
    Binds `port` (`Lagrange.Engine.Harness`, ...) to `implementation` for this
    test; `Lagrange.Engine.Port.AgentRuns` is bound through the test's
    configuration (`engine/FR-613`).
    """
    @spec bind(module(), module()) :: :ok
    def bind(AgentRuns, adapter),
      do: LagrangeTestKit.Config.with_config(:lagrange_engine, [{AgentRuns, adapter: adapter}])

    def bind(port, implementation),
      do: Lagrange.Engine.Binding.bind(Map.fetch!(@ports, port), implementation)

    @doc "Binds every engine port to its fake for this test."
    @spec bind_fakes() :: :ok
    def bind_fakes,
      do: Enum.each(@fakes, fn {key, fake} -> Lagrange.Engine.Binding.bind(key, fake) end)

    @doc false
    @spec put_tenant(map()) :: :ok
    def put_tenant(%_{} = tenant), do: tenant |> Map.from_struct() |> put_tenant()
    def put_tenant(%{} = tenant), do: Lagrange.Engine.Tenants.Fake.put_tenant(tenant)

    @doc """
    Scripts `role`'s model replies: a list answers in order and a turn past
    it raises; a function of the prompt answers every turn.
    """
    @spec script(atom(), [Lagrange.Engine.Harness.Fake.reply()] | (term() -> String.t() | map())) ::
            :ok
    defdelegate script(role, replies), to: Lagrange.Engine.Harness.Fake

    @doc "The prompts `role` was sent under this test, in order."
    @spec prompts(atom()) :: [String.t() | [map()]]
    defdelegate prompts(role), to: Lagrange.Engine.Harness.Fake, as: :calls

    @doc """
    `role`'s decision on `reply` (`agents/FR-474`), with no run and no
    database. `role` is a pipeline role or a role module; a binary reply is
    decoded as the engine decodes a text reply; `input` sets the decision
    input's `phase` (`:execute` by default), `pass`, `input`, `plan` and
    `known`.
    """
    @spec decide(atom() | module(), map() | String.t(), map() | keyword()) :: Role.decision()
    def decide(role, reply, input \\ %{}) do
      role_module(role).decide(read(reply), Base.decision_input(input))
    end

    defp role_module(role) do
      case Base.module_for(role) do
        {:ok, module} ->
          module

        {:error, _not_a_role} ->
          if Code.ensure_loaded?(role) and function_exported?(role, :decide, 2),
            do: role,
            else: raise(ArgumentError, "#{inspect(role)} is neither a role nor a role module")
      end
    end

    defp read(reply) when is_map(reply), do: reply

    defp read(reply) when is_binary(reply) do
      case Reply.decode(reply) do
        {:ok, decoded} -> decoded
        {:error, reason} -> raise ArgumentError, "the reply does not read: #{inspect(reason)}"
      end
    end

    @doc """
    Admits a run of `pipeline` on `instruction` and drains it until it ends or
    parks at an open gate. `scope:` is required; `route:`, `project:`,
    `thread:` and `environment_id:` override what the kit makes, and
    `admit:` adds attributes to the run's admission (`experiment_arm_id:`).
    `until:` stops this drive before any stage of that role starts, its job
    left queued, with the report's stop `{:until, role}`; `until: :next`
    stops it before the first stage of any role but the one it started at.
    `from:` and `input:` are `admit/3`'s.
    """
    @spec run(module(), String.t() | map(), keyword()) :: Report.t()
    def run(flow, input, opts) when is_map(input) do
      %Report{run: run, scope: scope} = start(flow, input, opts)
      drive(run, scope, Keyword.get_lazy(opts, :until, &until_role/0))
    end

    def run(pipeline, instruction, opts) do
      %Report{run: run, scope: scope} = admit(pipeline, instruction, opts)
      drive(run, scope, Keyword.get_lazy(opts, :until, &until_role/0))
    end

    @doc false
    @spec admit(module(), String.t(), keyword()) :: Report.t()
    def admit(pipeline, instruction, opts) do
      scope = Keyword.fetch!(opts, :scope)
      route = Keyword.get_lazy(opts, :route, fn -> first_route(pipeline) end)
      {role, _pass} = start = start_stage(pipeline, route, Keyword.get(opts, :from))
      input = Map.merge(%{"objective" => instruction}, Map.new(Keyword.get(opts, :input, %{})))

      run =
        pipeline
        |> home(scope, opts)
        |> Map.merge(%{
          tenant_id: scope.tenant.id,
          pipeline: Info.pipeline_name(pipeline),
          route: route,
          instruction: instruction,
          starting_stage: role,
          environment_id: Keyword.get(opts, :environment_id),
          scope_snapshot: %{"tenant_id" => scope.tenant.id}
        })
        |> Map.merge(Map.new(Keyword.get(opts, :admit, [])))
        |> Engine.admit_run!(scope: scope)

      {:ok, _job} = StageWorker.enqueue(run, start, input)
      Report.read(run.id, scope)
    end

    defp start_stage(pipeline, route, nil), do: Routes.start(pipeline, route)
    defp start_stage(_pipeline, _route, {role, pass}), do: {role, pass}

    defp start_stage(pipeline, route, role) when is_atom(role) do
      case Routes.start(pipeline, route) do
        {^role, _pass} = start ->
          start

        _elsewhere ->
          case Enum.find(Info.stages(pipeline), &(&1.role == role)) do
            %{pass: pass} -> {role, pass}
            nil -> raise ArgumentError, "#{inspect(pipeline)} has no stage of #{inspect(role)}"
          end
      end
    end

    @doc """
    Admits a run of `flow` on `input` without driving it (`agents/FR-464`),
    on a fake engine clock bound to the test unless one already is.
    """
    @spec start(module(), map(), keyword()) :: Report.t()
    def start(flow, input, opts) when is_map(input) do
      scope = Keyword.fetch!(opts, :scope)
      if !Clock.Fake.bound?(), do: Clock.Fake.bind()
      Process.put(@clock, :owned)
      {:ok, run} = Runner.start(flow, input, Keyword.take(opts, [:scope, :actor]))
      Report.read(run.id, scope)
    end

    @doc "Sends the report's run the signal `name` and drives it on; a run already over drops it (`engine/FR-547`)."
    @spec signal(Report.t(), atom(), map()) :: Report.t()
    def signal(%Report{run: run, scope: scope}, name, payload) do
      case AgentRuns.signal(run.id, name, payload, scope: scope) do
        :ok -> :ok
        {:error, %AgentRuns.Refused{reason: :run_finished}} -> :ok
      end

      drive(run, scope)
    end

    @doc "Moves the engine clock `ms` on and drives the jobs now due (`agents/FR-464`)."
    @spec tick(Report.t(), non_neg_integer()) :: Report.t()
    def tick(%Report{run: run, scope: scope}, ms) do
      if !Clock.Fake.bound?(), do: Clock.Fake.bind()
      _now = Clock.Fake.advance(ms)
      drive(run, scope)
    end

    @doc """
    Decides the report's open gate with `decision` and drives the run on: an
    atom is an action name, and a map is its `"action"` with the inputs; the
    map's keys the action does not declare are recorded as given.
    """
    @spec answer(Report.t(), atom() | map()) :: Report.t()
    def answer(%Report{gate: %{}} = report, decision) when is_atom(decision),
      do: answer(report, decision, %{})

    def answer(%Report{gate: %{}} = report, decision) when is_map(decision) do
      {action, inputs} = Map.pop(decision, "action")
      decide(report, action, inputs, record: inputs)
    end

    def answer(%Report{gate: nil, run: run}, _decision),
      do: raise(ArgumentError, "run #{run.id} has no open gate to answer (#{run.state})")

    @doc """
    Answers the report's open gate by `action` and drives the run on; raises
    the `Lagrange.Engine.Gate.InvalidAnswer` a refused answer returns. The third
    argument is the inputs, or options (`testing/FR-034`): `inputs:`,
    `refuses: true` for an answer meant to be refused, `drive: false` to read
    the report back without driving the run, and any `Gates.decide/4` option.
    An action the gate does not declare raises `ArgumentError` before the
    engine decides, unless `refuses: true`.
    """
    @spec answer(Report.t(), atom() | String.t(), map() | keyword()) :: Report.t()
    def answer(%Report{gate: %{}} = report, action, inputs) when is_map(inputs),
      do: decide(report, action, inputs, [])

    def answer(%Report{gate: %{}} = report, action, opts) when is_list(opts) do
      {inputs, opts} = Keyword.pop(opts, :inputs, %{})
      decide(report, action, inputs, opts)
    end

    def answer(%Report{gate: nil, run: run}, _action, _inputs),
      do: raise(ArgumentError, "run #{run.id} has no open gate to answer (#{run.state})")

    defp decide(
           %Report{gate: %{id: gate_id}, run: run, scope: scope} = report,
           action,
           inputs,
           opts
         ) do
      {refuses?, opts} = Keyword.pop(opts, :refuses, false)
      {drive?, opts} = Keyword.pop(opts, :drive, true)
      if !refuses?, do: declared!(report, action)

      case Gates.decide(gate_id, action, inputs, [scope: scope] ++ opts) do
        {:ok, _run} when drive? -> drive(run, scope)
        {:ok, _run} -> Report.read(run.id, scope)
        {:error, %Lagrange.Engine.Gate.InvalidAnswer{} = invalid} -> raise invalid
        {:error, reason} -> raise ArgumentError, "gate #{gate_id} refused: #{inspect(reason)}"
      end
    end

    defp declared!(_report, nil), do: :ok

    defp declared!(%Report{gate: gate, run: run}, action) do
      case Pipelines.gate_declaration(run, gate.kind) do
        %{actions: [_ | _] = actions} ->
          names = Enum.map(actions, & &1.name)

          if to_string(action) not in Enum.map(names, &to_string/1) do
            raise ArgumentError,
                  "gate #{inspect(gate.kind)} of run #{run.id} declares no action " <>
                    "#{inspect(action)}; it declares #{Enum.map_join(names, ", ", &inspect/1)}. " <>
                    "Mark an answer meant to be refused with `refuses: true`"
          end

        _undeclared ->
          :ok
      end
    end

    @doc """
    The action names every gate reachable from `pipeline` declares: its own
    gates and the engine's (`testing/FR-034`).
    """
    @spec actions(module()) :: [atom()]
    def actions(pipeline) do
      for module <- [pipeline, Lagrange.Engine.Declaration],
          gate <- Info.gates(module),
          action <- gate.actions,
          uniq: true,
          do: action.name
    end

    @surface [
      %{
        entry: {Lagrange.Engine.Test, :settle, 2},
        practice: "drain-once",
        replaces: [],
        example: "test/lagrange/engine/settle_test.exs"
      },
      %{
        entry: {Lagrange.Engine.Test.Generators, :run, 1},
        practice: "seed-state-directly",
        replaces: [],
        example: "test/lagrange/test_kit/given_names_test.exs"
      },
      %{
        entry: {Lagrange.Engine.Test.Generators, :project, 1},
        practice: "seed-state-directly",
        replaces: [],
        example: "test/lagrange/test_kit/given_names_test.exs"
      }
    ]

    @doc "This kit's rows of the test kit's surface (`testing/FR-055`)."
    @spec surface() :: [map()]
    def surface, do: @surface

    @doc """
    Drives the report's run on after the test acted on it through the product
    (a gate decided or expired by its own module) and reads it again.
    """
    @spec resume(Report.t()) :: Report.t()
    def resume(%Report{run: run, scope: scope}), do: settle(run, scope)

    @doc """
    Runs the stage work of `run` (a run or its id) until its own stages and
    jobs are done, and reads it back (`testing/FR-067`). A stage snoozed at a
    full stage cap runs once a slot frees, within the test's deadline; other
    tests' stages are not waited on. Past the deadline it raises naming the
    run, its state and the jobs left.
    """
    @spec settle(Run.t() | Ecto.UUID.t(), term()) :: Report.t()
    def settle(%Run{} = run, scope), do: drive(run, scope)
    def settle(run_id, scope) when is_binary(run_id), do: settle(fetch_run(run_id), scope)

    @doc """
    Begins `role`'s stage of `run` with the key the engine derives for it and
    executes it in the calling process (`engine/FR-611`); `retry: true` runs
    it as a person's retry.
    """
    @spec run_stage(Run.t(), atom(), term(), keyword()) ::
            {:ok, Ash.Resource.record()} | {:error, term()}
    def run_stage(run, role, scope, opts \\ []) do
      run = Engine.get_run!(run.id, scope: scope)
      attrs = stage_attrs(run, role)
      key = Reuse.stage_key(run, attrs)
      stage = Engine.begin_stage!(Map.put(attrs, :key, key && Key.to_string(key)), scope: scope)

      {:ok, module} = Executor.implementation(Pipelines.for_run(run), {role, nil})
      {:ok, context} = Context.new(run, stage, module)

      _ =
        StageExecution.execute(%{context | resumed?: Keyword.get(opts, :retry, false)}, :created)

      Engine.get_stage(stage.id, scope: scope)
    end

    @doc "The key `role`'s stage of `run` would be begun with, as the stage row stores it, or `nil`."
    @spec stage_key(Run.t(), atom()) :: String.t() | nil
    def stage_key(run, role) do
      case Reuse.stage_key(run, stage_attrs(run, role)) do
        nil -> nil
        key -> Key.to_string(key)
      end
    end

    defp stage_attrs(run, role),
      do: %{
        run_id: run.id,
        role: role,
        pass: nil,
        attempt: 1,
        input: %{"instruction" => run.instruction}
      }

    @doc """
    Routes the finished `stage` of `run` as its step's `after` checks would
    on `answers`, `{check, :passed | :failed | :not_run, detail}` each, and
    returns the run as it stands after (`engine/FR-612`).
    """
    @spec follow(Run.t(), Ash.Resource.record(), [{atom(), Check.Verdict.kind(), term()}]) ::
            Run.t()
    def follow(run, stage, answers) when is_list(answers) do
      {context, _module, _step} = settlement(run, stage)
      enact(context, Enum.map(answers, &verdict/1))
    end

    @doc """
    Runs the `after` checks of `stage`'s step on the artifacts it recorded,
    then follows their verdicts as `follow/3` does (`engine/FR-612`).
    """
    @spec judge(Run.t(), Ash.Resource.record()) :: Run.t()
    def judge(run, stage) do
      {context, module, step} = settlement(run, stage)

      verdicts =
        Checks.judge(module, step, :after, %Check.Context{
          run: context.run,
          stage: stage,
          step: step,
          scope: context.scope,
          artifacts: Checks.artifacts(module, step, :after, context.run, stage.id)
        })

      enact(context, verdicts)
    end

    defp settlement(run, stage) do
      run = fetch_run(run.id)
      module = Pipelines.for_run(run)
      step = {stage.role, Map.get(stage, :pass)}
      {:ok, role_module} = Executor.implementation(module, step)
      {:ok, context} = Context.new(run, stage, role_module)
      {context, module, step}
    end

    defp enact(%Context{run: run, stage: stage} = context, verdicts) do
      module = Pipelines.for_run(run)
      step = {stage.role, Map.get(stage, :pass)}
      routed = Checks.route(module, step, :after, verdicts, run: run, stage: stage)
      next = Pipeline.follow(run, stage, routed, Checks.failures(module, verdicts))
      :ok = StageSettlement.enact(context, next, nil)
      fetch_run(run.id)
    end

    defp verdict({check, :not_run, detail}),
      do: %Check.Verdict{check: check, verdict: :not_run, reason: detail}

    defp verdict({check, kind, detail}) when kind in [:passed, :failed],
      do: %Check.Verdict{check: check, verdict: kind, report: detail}

    @doc """
    Every process running a stage on this node: the stage waiters and the
    role processes. A run that ended or parked leaves none, so a test of
    one asserts this is `[]`.
    """
    @spec stage_processes() :: [pid()]
    defdelegate stage_processes, to: Lagrange.Engine.StageRunner, as: :processes

    defp home(pipeline, scope, opts) do
      if Info.conversation?(pipeline) do
        project =
          Keyword.get_lazy(opts, :project, fn -> tenant_project(scope.tenant.id) end)

        thread =
          Keyword.get_lazy(opts, :thread, fn ->
            Engine.open_thread!(scope.tenant.id, project.id, %{title: "kit"}, scope: scope)
          end)

        %{project_id: project.id, thread_id: thread.id}
      else
        %{}
      end
    end

    @doc false
    @spec home(map()) :: :ok
    def home(%{owner_ref: tenant_id} = project) do
      Process.put({__MODULE__, :project, tenant_id}, project)
      :ok
    end

    defp tenant_project(tenant_id) do
      with nil <- Process.get({__MODULE__, :project, tenant_id}) do
        project = Lagrange.Engine.Test.Glue.impl().project(tenant_id)
        :ok = home(project)
        project
      end
    end

    defp first_route(pipeline) do
      case Info.routes(pipeline) do
        [route | _] -> route.name
        [] -> raise ArgumentError, "#{inspect(pipeline)} declares no route"
      end
    end

    defp drive(run, scope), do: drive(run, scope, until_role())

    defp drive(%Run{id: run_id} = run, scope, until) do
      deadline = System.monotonic_time(:millisecond) + within_ms()
      mode = clock_mode()
      Process.delete(@advanced)
      settled = settle(run_id, @drain_rounds, deadline, false, bound(until, run), mode)
      if mode == :implicit, do: Process.put(@clock, {:implicit, Clock.Fake.now()})

      case settled do
        :settled -> stopped(run_id, scope)
        {:until, _role} = stop -> %{Report.read(run_id, scope) | stop: stop}
        limit -> stuck!(run_id, scope, limit)
      end
    end

    @doc false
    @spec within(pos_integer()) :: :ok
    def within(ms) when is_integer(ms) and ms > 0 do
      Process.put({__MODULE__, :within}, ms)
      :ok
    end

    defp within_ms, do: Process.get({__MODULE__, :within}, @waiter_timeout_ms)

    @doc """
    Stops each later drive in this test before any stage of `role` starts,
    its job left queued, with the report's stop `{:until, role}`; `nil`
    clears the bound.
    """
    @spec until(atom() | nil) :: :ok
    def until(nil) do
      Process.delete({__MODULE__, :until})
      :ok
    end

    def until(role) when is_atom(role) do
      Process.put({__MODULE__, :until}, role)
      :ok
    end

    defp until_role, do: Process.get({__MODULE__, :until})

    defp bound(:next, %Run{starting_stage: role}), do: {:next, role}
    defp bound(until, _run), do: until

    defp clock_mode do
      case {Process.get(@clock), Clock.Fake.bound?()} do
        {:real, false} -> :real
        {{:implicit, at}, true} -> if Clock.Fake.now() == at, do: :implicit, else: owned()
        {_mode, true} -> owned()
        {_mode, false} -> implicit()
      end
    end

    defp owned do
      Process.put(@clock, :owned)
      :owned
    end

    defp implicit do
      :ok = Clock.Fake.bind()
      :implicit
    end

    defp settle(_run_id, 0, _deadline, _scheduled?, _until, _mode), do: :round_cap

    defp settle(run_id, rounds, deadline, scheduled?, until, mode) do
      case next(run_id, until) do
        nil -> drain_round(run_id, rounds, deadline, scheduled?, until, mode)
        role -> {:until, role}
      end
    end

    defp drain_round(run_id, rounds, deadline, scheduled?, until, mode) do
      ran = drain(run_id, due(scheduled?, mode), not scheduled? and is_nil(until))

      cond do
        await_waiters(run_id) -> settle(run_id, rounds - 1, deadline, false, until, mode)
        ran > 0 and not scheduled? -> settle(run_id, rounds - 1, deadline, false, until, mode)
        mode == :owned -> :settled
        not snoozed?(run_id) -> :settled
        mode == :implicit -> advance_to_next(run_id, rounds, deadline, until)
        System.monotonic_time(:millisecond) >= deadline -> :deadline
        true -> slot_wait(run_id, rounds, deadline, until)
      end
    end

    defp advance_to_next(run_id, rounds, deadline, until) do
      case {System.monotonic_time(:millisecond) >= deadline, until_next(run_id)} do
        {true, _ms} ->
          :deadline

        {false, 0} ->
          settle(run_id, rounds - 1, deadline, false, until, :implicit)

        {false, ms} ->
          if Process.put(@advanced, true), do: pause(@slot_wait_ms)
          _now = Clock.Fake.advance(ms)
          settle(run_id, rounds, deadline, true, until, :implicit)
      end
    end

    defp pause(ms) do
      receive do
      after
        ms -> :ok
      end
    end

    defp slot_wait(run_id, rounds, deadline, until) do
      left = max(deadline - System.monotonic_time(:millisecond), 0)

      receive do
      after
        min(max(until_next(run_id), @slot_wait_ms), left) ->
          settle(run_id, rounds, deadline, true, until, :real)
      end
    end

    defp until_next(run_id) do
      case jobs_left(run_id) do
        [%Oban.Job{scheduled_at: at} | _] ->
          max(div(DateTime.diff(at, Clock.now(), :microsecond) + 999, 1000), 0)

        [] ->
          0
      end
    end

    defp next(_run_id, nil), do: nil
    defp next(run_id, {:next, role}), do: queued_role(run_id, &(&1 != Atom.to_string(role)))
    defp next(run_id, role), do: queued_role(run_id, &(&1 == Atom.to_string(role)))

    defp queued_role(run_id, matches?) do
      worker = inspect(StageWorker)

      Enum.find_value(jobs_left(run_id), fn job ->
        name = job.args["role"]
        if job.worker == worker and matches?.(name), do: String.to_existing_atom(name)
      end)
    end

    defp drain(run_id, with_scheduled, recursion?) do
      queues =
        Enum.uniq(@queues ++ Enum.map(jobs_left(run_id), &String.to_existing_atom(&1.queue)))

      if with_scheduled do
        LagrangeTestKit.Queries.stage_own_jobs(
          &Oban.Repo.query!(Oban.config(), &1, &2),
          Enum.map(queues, &Atom.to_string/1),
          with_scheduled
        )
      end

      Enum.reduce(queues, 0, fn queue, ran ->
        drained = Oban.drain_queue(queue: queue, with_recursion: recursion?)

        ran + drained.success + drained.failure
      end)
    end

    defp snoozed?(run_id),
      do: jobs_left(run_id) != [] and fetch_run(run_id).state != :waiting

    defp stopped(run_id, scope) do
      report = Report.read(run_id, scope)

      case stop(report.run, report.gate, jobs_left(run_id)) do
        nil -> stuck!(run_id, scope, :nothing_to_run)
        :ended -> %{report | stop: :ended, listeners: listened(run_id)}
        stop -> %{report | stop: stop}
      end
    end

    @doc """
    Whether each later drive in this test runs the listener jobs its run's
    terminal signals queued (`engine/FR-595`); on by default.
    """
    @spec listeners(boolean()) :: :ok
    def listeners(on?) when is_boolean(on?) do
      Process.put({__MODULE__, :listeners}, on?)
      :ok
    end

    @listener_queue :test_kit_listeners

    defp listened(run_id) do
      jobs = signal_jobs(run_id)

      cond do
        jobs == [] ->
          []

        Process.get({__MODULE__, :listeners}, true) ->
          ids = Enum.map(jobs, & &1.id)

          Oban.Repo.update_all(
            Oban.config(),
            from(j in Oban.Job, where: j.id in ^ids),
            set: [queue: Atom.to_string(@listener_queue)]
          )

          Oban.drain_queue(queue: @listener_queue, with_recursion: true, with_scheduled: true)
          Enum.map(jobs, &(&1.args["listener"] || &1.worker))

        true ->
          Logger.info(
            "the kit left #{length(jobs)} listener job(s) of run #{run_id} queued (listeners: false)"
          )

          []
      end
    end

    defp signal_jobs(run_id) do
      Oban.Repo.all(
        Oban.config(),
        from(j in Oban.Job,
          where:
            j.state in ["available", "scheduled", "retryable"] and
              fragment("?->'payload'->>'run_id' = ?", j.args, ^run_id),
          order_by: j.id
        )
      )
    end

    defp stop(%Run{state: state}, gate, jobs) do
      cond do
        state in Run.terminal_states() -> :ended
        gate -> :gate
        jobs != [] and (Clock.Fake.bound?() or state == :waiting) -> :timer
        state == :waiting -> :signal
        true -> nil
      end
    end

    defp stuck!(run_id, scope, limit) do
      run = Engine.get_run!(run_id, scope: scope)

      raise RuntimeError, """
      the kit stopped driving run #{run_id} at #{reason(limit)}, with the run #{run.state} \
      at #{inspect(run.current_stage)}; jobs left: #{describe(jobs_left(run_id))}\
      """
    end

    defp reason(:round_cap) do
      if Clock.Fake.bound?(),
        do:
          "the #{@drain_rounds}-round cap, the fake clock reading #{DateTime.to_iso8601(Clock.now())}",
        else: "the #{@drain_rounds}-round cap"
    end

    defp reason(:deadline), do: "the #{within_ms()} ms deadline"
    defp reason(:nothing_to_run), do: "a round with nothing left to run and nothing to wait on"

    defp describe([]), do: "none"

    defp describe(jobs) do
      Enum.map_join(jobs, ", ", fn job ->
        "#{job.queue}/#{job.args["role"] || job.worker} #{job.state} at #{job.scheduled_at}"
      end)
    end

    defp jobs_left(run_id) do
      queues = Enum.map(@queues, &Atom.to_string/1)

      Oban.Repo.all(
        Oban.config(),
        from(j in Oban.Job,
          where:
            (j.queue in ^queues or j.worker == ^inspect(StageWorker)) and
              j.state in ["available", "scheduled", "retryable"] and
              fragment("?->>'run_id' = ?", j.args, ^run_id),
          order_by: j.scheduled_at
        )
      )
    end

    defp fetch_run(run_id), do: Ash.get!(Run, run_id, authorize?: false)

    defp due(_scheduled?, mode) when mode in [:implicit, :owned], do: Clock.now()
    defp due(true, :real), do: Clock.now()
    defp due(false, :real), do: false

    defp await_waiters(run_id) do
      case Enum.uniq(registered(run_id) ++ started_by(self())) do
        [] ->
          false

        waiters ->
          Enum.each(waiters, &await_down/1)
          true
      end
    end

    defp registered(run_id),
      do:
        for(
          {pid, _value} <- Registry.lookup(Lagrange.Engine.StageRunner.registry(), run_id),
          do: pid
        )

    @doc """
    Kills the stage processes `test_pid` started, directly or through its
    tasks, and waits until they are down. `on_exit` callbacks run in another
    process, so capture `test = self()` in the test and pass it here.

    Each is killed while it holds no database connection: one killed holding
    a connection it checked out ends the test's sandbox ownership.
    A stage that calls this is killed last, at the call.
    """
    @spec stop_started_by(pid()) :: :ok
    def stop_started_by(test_pid) do
      {caller, pids} = test_pid |> started_by() |> Enum.split_with(&(&1 == self()))
      deadline = System.monotonic_time(:millisecond) + @waiter_timeout_ms
      Enum.each(pids, &kill_between_queries(&1, deadline))
      Enum.each(pids, &await_down/1)
      if caller != [], do: Process.exit(self(), :kill)
      :ok
    end

    defp kill_between_queries(pid, deadline) do
      cond do
        not suspend(pid) ->
          :ok

        holds_connection?(pid) and System.monotonic_time(:millisecond) < deadline ->
          :erlang.resume_process(pid)
          Process.sleep(5)
          kill_between_queries(pid, deadline)

        true ->
          Process.exit(pid, :kill)
      end
    end

    defp suspend(pid) do
      :erlang.suspend_process(pid)
    rescue
      ArgumentError -> false
    end

    defp holds_connection?(pid),
      do:
        Enum.any?(
          :ets.all(),
          &(:ets.info(&1, :owner) == pid and :ets.info(&1, :name) == DBConnection.Holder)
        )

    defp started_by(test_pid) do
      for pid <- Lagrange.Engine.StageRunner.processes(),
          {:dictionary, dictionary} <- [Process.info(pid, :dictionary)],
          test_pid in Keyword.get(dictionary, :"$callers", []),
          do: pid
    end

    defp await_down(pid) do
      ref = Process.monitor(pid)

      receive do
        {:DOWN, ^ref, :process, ^pid, _reason} -> :ok
      after
        @waiter_timeout_ms -> raise "the stage waiter #{inspect(pid)} did not settle"
      end
    end
  end
end
