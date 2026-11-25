defmodule LagrangeTestKit.Mutants do
  @moduledoc """
  Proves a kit's laws (`verification/FR-1240`): each law passes on a fixture
  declaration and fails on the fixture after the smallest edit it must catch.

  The kit's own suite calls it:

      assert LagrangeTestKit.Mutants.prove(MyKit, %{
               base_example: {fixture_source, {"max: 10", "max: 0"}},
               tenant_isolation: {Sound, Leaky}
             }) == []

  A proof is a declaration's source, its module named `FIXTURE`, with the
  text edit that makes the mutant, or the two compiled modules. A law with
  no proof is a finding too.
  """
  @moduledoc tier: :public

  @type proof ::
          {source :: String.t(), {from :: String.t(), to :: String.t()}} | {module(), module()}

  @doc "The laws of `kit` that miss their mutant or fail their fixture, one line each."
  @spec prove(module(), %{atom() => proof()}) :: [String.t()]
  def prove(kit, proofs) do
    for extension <- kit.extensions(),
        law <- kit.laws(extension),
        line = finding(kit, law, proofs) do
      "#{inspect(kit)}: law #{inspect(law.key)}: #{line} (mutant: #{law.mutant})"
    end
  end

  defp finding(_kit, %{key: key} = law, proofs) do
    case proofs do
      %{^key => proof} -> judge(law, declarations(proof))
      _none -> "no proof applies its mutant to a fixture"
    end
  end

  defp judge(_law, {:error, why}), do: why

  defp judge(law, {sound, mutant}) do
    case {run(law, sound), run(law, mutant)} do
      {:passed, {:failed, _message}} -> nil
      {:passed, :passed} -> "passes on its mutant"
      {:passed, {:crashed, why}} -> "crashes on its mutant: #{why}"
      {{_result, why}, _mutant} -> "fails on the unmutated fixture: #{why}"
    end
  end

  # Only an assertion is a verdict: a law that crashes on the mutant has not caught it.
  defp run(law, declaration) do
    law.run.(declaration)
    :passed
  rescue
    error in ExUnit.AssertionError -> {:failed, error.message}
    error -> {:crashed, Exception.message(error)}
  end

  defp declarations({source, {from, to}}) when is_binary(source) do
    if String.contains?(source, from),
      do: {compile(source), source |> String.replace(from, to) |> compile()},
      else: {:error, "its edit's text #{inspect(from)} is not in the fixture"}
  rescue
    error -> {:error, "a fixture does not compile: #{Exception.message(error)}"}
  end

  defp declarations({sound, mutant}) when is_atom(sound) and is_atom(mutant), do: {sound, mutant}

  defp compile(source) do
    name = "LagrangeTestKit.Mutants.Fixture#{System.unique_integer([:positive])}"
    Code.compile_string(String.replace(source, "FIXTURE", name))
    Module.concat([name])
  end
end
