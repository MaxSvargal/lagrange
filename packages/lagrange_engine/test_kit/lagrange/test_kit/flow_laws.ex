if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.FlowLaws do
    @moduledoc """
    The property each `compensates` of a flow derives (`verification/FR-1244`):
    a drawn sequence of inputs, each running the step and its compensation as
    the product's member of a fresh tenant, leaves the tenant's rows as they
    were. An input the step refuses proves nothing, and a property of which
    no step ran fails. A failure names the step and each leftover row.
    """
    @moduledoc tier: :internal

    alias Lagrange.Engine.Flow.Dsl.Compensates
    alias Lagrange.Engine.Flow.Info
    alias Lagrange.Engine.Test.ExampleStep, as: Step
    alias Lagrange.Examples.{Given, Properties, TenantRows}

    @doc "Runs every law of `flow`. `product:` is the product module, `context:` the test's."
    @spec assert_laws(module(), keyword()) :: :ok
    def assert_laws(flow, opts \\ []) do
      for law <- Info.compensates(flow), do: check(flow, law, opts)
      :ok
    end

    @doc "Checks `law` of `flow`; `:ok`, or raises with the shrunk inputs."
    @spec check(module(), Compensates.t(), keyword()) :: :ok
    def check(flow, %Compensates{} = law, opts \\ []) do
      context = Keyword.get(opts, :context, %{file: inspect(flow), line: 0})
      {:ok, step} = Info.step(flow, law.step)
      built = Given.base(:member, opts[:product])
      resources = TenantRows.resources(law.over || domains(flow))
      draws = StreamData.list_of(input(law), min_length: 1, max_length: 3)
      ran = :counters.new(1, [])

      Properties.check(subject(flow, law), draws, context, &reproduce/1, fn inputs ->
        before = TenantRows.records(resources, built)
        results = Enum.map(inputs, &run(flow, step, &1, built))
        now = TenantRows.records(resources, built)
        left = TenantRows.rows(now, before)
        held = TenantRows.rows(before, before)

        cond do
          failed = Enum.find(results, &match?({:compensation_failed, _why}, &1)) ->
            {:error, "#{inspect(law.step)}'s compensation failed: #{inspect(elem(failed, 1))}"}

          left != held ->
            {:error, trace(law, left, held)}

          true ->
            if :compensated in results, do: :counters.add(ran, 1, 1)
            :ok
        end
      end)

      if :counters.get(ran, 1) == 0 do
        raise ExUnit.AssertionError,
          message:
            "#{subject(flow, law)}: the step ran in none of #{Properties.runs()} runs; " <>
              "name a generator of its input with input: {Module, :fun}"
      end

      :ok
    end

    @doc "The subject key of `law`."
    @spec subject(module(), Compensates.t()) :: String.t()
    def subject(flow, %Compensates{step: step}), do: "#{inspect(flow)}.#{step}/compensates"

    defp run(flow, step, input, built) do
      Step.run(flow, step, Step.state(%{input: input}), Step.context(step, built), true)
    end

    defp input(%Compensates{input: {module, fun}}), do: apply(module, fun, [])
    defp input(%Compensates{input: nil}), do: StreamData.constant(%{})

    defp domains(flow),
      do: LagrangeTestKit.Config.ash_domains([Application.get_application(flow)])

    defp trace(law, left, held) do
      "#{inspect(law.step)} and its compensation do not leave the state before the step: " <>
        "left over #{show(TenantRows.missing(left, held))}, gone #{show(TenantRows.missing(held, left))}"
    end

    defp show([]), do: "nothing"
    defp show(rows), do: TenantRows.show(rows)

    defp reproduce(inputs), do: "Inputs: #{inspect(inputs, limit: :infinity)}"
  end
end
