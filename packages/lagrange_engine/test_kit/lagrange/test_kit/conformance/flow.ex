if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Config) do
  defmodule Lagrange.Engine.Flow.Conformance do
    @moduledoc """
    Conformance of a flow's next version to the runs its last version left
    in flight (`agents/FR-543`). Each check starts a run on `from`, deploys
    `to` under the same pipeline name, and drives the run on:

        defmodule MyApp.Flows.PublishVersionsTest do
          use MyApp.DataCase, async: false

          alias Lagrange.Engine.Flow.Conformance

          test "a run waiting on the renamed review completes", %{scope: scope} do
            Conformance.assert_renamed(MyApp.Flows.Publish.V1, MyApp.Flows.Publish,
              scope: scope,
              signal: {:reviewed, %{}}
            )
          end

          test "a job at the retired enrich resumes at publish", %{scope: scope} do
            Conformance.assert_retired(MyApp.Flows.Publish.V1, MyApp.Flows.Publish,
              scope: scope,
              at: :enrich,
              signals: [reviewed: %{}]
            )
          end
        end

    Each check swaps the pipeline registry for its test, so the test is
    `async: false`.
    """
    @moduledoc tier: :internal

    import ExUnit.Assertions

    alias Lagrange.Engine.Pipeline.Info
    alias Lagrange.Engine.Test

    @doc """
    S1: a run waiting under `from` completes under `to` once `signal:` is
    sent, and no step of `to` runs twice under any of its names.
    """
    @spec assert_renamed(module(), module(), keyword()) :: Test.Report.t()
    def assert_renamed(from, to, opts) do
      {name, payload} = Keyword.fetch!(opts, :signal)
      waiting = Test.run(from, Keyword.get(opts, :input, %{}), scope: opts[:scope])
      assert waiting.run.state == :waiting

      deploy(to)
      done = Test.signal(waiting, name, payload)

      assert done.run.state == :completed
      steps = Enum.frequencies_by(done.stages, &current(to, &1.role))
      assert for({step, n} <- steps, n > 1, do: step) == []
      done
    end

    defp current(flow, role) do
      case Lagrange.Engine.Flow.Info.resolve(flow, role) do
        {_found, step} -> step.name
        :error -> role
      end
    end

    @doc """
    S2: a job parked before `at:` under `from` resumes under `to` at the step
    `to` retires `at` to, and completes.
    """
    @spec assert_retired(module(), module(), keyword()) :: Test.Report.t()
    def assert_retired(from, to, opts) do
      parked = park(from, opts)
      deploy(to)
      done = Test.resume(parked)

      assert done.run.state == :completed
      done
    end

    @doc """
    S3: a job parked before `at:` under `from` fails its run with
    `:flow_changed` under `to`, naming the flow and the step.
    """
    @spec assert_dropped(module(), module(), keyword()) :: Test.Report.t()
    def assert_dropped(from, to, opts) do
      parked = park(from, opts)
      deploy(to)
      ended = Test.resume(parked)

      assert {ended.run.state, ended.run.terminal_cause} == {:failed, :flow_changed}
      assert [terminal] = for(%{kind: :terminal} = event <- ended.events, do: event.payload)

      assert Map.get(terminal, "detail", Map.get(terminal, :detail)) == %{
               "flow" => to_string(Info.pipeline_name(to)),
               "step" => to_string(Keyword.fetch!(opts, :at))
             }

      ended
    end

    defp park(from, opts) do
      at = Keyword.fetch!(opts, :at)
      Test.until(at)

      try do
        started = Test.run(from, Keyword.get(opts, :input, %{}), scope: opts[:scope])

        parked =
          Enum.reduce(Keyword.get(opts, :signals, []), started, fn {name, payload}, report ->
            Test.signal(report, name, payload)
          end)

        assert parked.stop == {:until, at}
        parked
      after
        Test.until(nil)
      end
    end

    defp deploy(flow) do
      registry = Lagrange.Engine.Config.pipelines()
      name = Info.pipeline_name(flow)
      module = Module.concat(__MODULE__, "Registry#{System.unique_integer([:positive])}")

      pipelines =
        Enum.map(registry.declared(), fn declared ->
          if Info.pipeline_name(declared) == name, do: flow, else: declared
        end)

      Module.create(
        module,
        quote do
          use Lagrange.Engine.Registry,
            default: unquote(registry.configured()),
            pipelines: unquote(pipelines),
            retired: unquote(registry.retired_pipelines())
        end,
        Macro.Env.location(__ENV__)
      )

      LagrangeTestKit.Config.with_config(:lagrange_engine, [
        {Lagrange.Engine, Keyword.put(Lagrange.Engine.Config.all(), :pipelines, module)}
      ])
    end
  end
end
