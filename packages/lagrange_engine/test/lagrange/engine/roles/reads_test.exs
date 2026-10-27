defmodule Lagrange.Engine.Roles.ReadsTest do
  @moduledoc "Each role's `reads/0` against its source (`agents/FR-278`)."

  use ExUnit.Case, async: true

  alias Lagrange.Engine.Atlas.Reads
  alias Lagrange.Engine.Roles.Base

  describe "agents/FR-278: a role declares what it reads" do
    for role <- Base.implemented() do
      @tag subject: "Lagrange.Engine.Atlas.Reads##{role}"
      test "#{role}'s reads/0 is what its source reads" do
        {:ok, module} = Base.module_for(unquote(role))

        case Reads.check(module) do
          {:ok, _paths} ->
            :ok

          {:error, %{undeclared: undeclared, unread: unread}} ->
            flunk("""
            #{unquote(role)}: reads/0 disagrees with #{inspect(module)}'s source.
            read but not declared: #{inspect(undeclared)}
            declared but never read: #{inspect(unread)}
            """)
        end
      end
    end
  end

  describe "agents/FR-278: what the source check counts as a read" do
    @tag subject: "Lagrange.Engine.Atlas.Reads#head_pattern"
    test "a head pattern rooted at the input, to its leaves" do
      source = """
      defmodule Probe do
        defp steps(%{"handoff" => %{"output" => %{"steps" => steps}}}), do: steps
        defp proof(%{"proof" => %{"source" => "proof", "output" => out} = proof}), do: {out, proof}
      end
      """

      assert Reads.found(source) == ["handoff.output.steps", "proof.output", "proof.source"]
    end

    @tag subject: "Lagrange.Engine.Atlas.Reads#access_chains"
    test "access chains, get_in and Map.get over input, and the injected readers" do
      source = """
      defmodule Probe do
        def a(input), do: input["conversation"]
        def b(input), do: input["handoff"]["from"]
        def c(input), do: get_in(input, ["handoff", "stage_id"])
        def d(input), do: Map.get(input, "directives")
        def e(input), do: {objective(input), Role.constraints(input)}
      end
      """

      assert Reads.found(source) ==
               ~w(constraints conversation directives handoff.from handoff.stage_id objective)
    end

    @tag subject: "Lagrange.Engine.Atlas.Reads#built_map"
    test "a map the code builds is not a read, nor a key outside the input" do
      source = """
      defmodule Probe do
        def a(steps), do: %{"plan" => steps}
        def b(%{"summary" => s}), do: s
        def c(output), do: output["verdict"]
      end
      """

      assert Reads.found(source) == []
    end

    @tag subject: "Lagrange.Engine.Atlas.Reads#comment"
    test "a reads: comment declares what the tree cannot show" do
      source = """
      defmodule Probe do
        def a(input, key), do: input[key] # reads: handoff.output.notes
      end
      """

      assert Reads.found(source) == ["handoff.output.notes"]
    end
  end
end
