# Promoted from openspec/changes/specify-code-with-contracts-and-examples/contract/derived_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Hosting.Promoted.SpecifyCodeWithContractsAndExamples.DerivedTest do
  @moduledoc """
  The product's domain registration seeds its named states: unset optional
  attributes stay nil, each example draws a fresh hostname, and a misspelt
  state fails the compile.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Hosting.Routing.DomainRegistration

  defp compile!(subject, examples) do
    assert {:ok, companion} = compile(subject, examples)
    companion
  end

  defp compile(subject, examples) do
    name = unique("DerivedExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: #{subject}, register: false

    #{examples}
    end
    """

    with {:ok, _} <- compile(source), do: {:ok, Module.concat([name])}
  end

  defp compile(source) do
    {:ok, source |> Code.compile_string() |> Enum.map(&elem(&1, 0))}
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp unique(stem),
    do:
      "Lagrange.Hosting.Promoted.SpecifyCodeWithContractsAndExamples.Fx.#{stem}#{System.unique_integer([:positive])}"

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/active-derived-leaves-optional-nil"
  test "an optional attribute a named state leaves unset is nil, whatever the seed" do
    companion =
      compile!("{Lagrange.Hosting.Routing.DomainRegistration, :read}", """
        example :registered do
          given registration: :active_derived
        end
      """)

    for _ <- 1..5 do
      built = Lagrange.Examples.build_given(companion, :registered)
      registration = Ash.get!(DomainRegistration, built.registration.id, authorize?: false)
      assert registration.released_at == nil
      assert registration.verified_at == nil
    end
  end

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/pending-custom-draws-fresh-hostnames"
  test "two examples of one named state hold different hostnames" do
    companion =
      compile!("{Lagrange.Hosting.Routing.DomainRegistration, :read}", """
        example :one do
          given registration: :pending_custom
        end

        example :two do
          given registration: :pending_custom
        end
      """)

    one = Lagrange.Examples.build_given(companion, :one).registration
    two = Lagrange.Examples.build_given(companion, :two).registration
    assert one.hostname != two.hostname
    assert one.verification_token != two.verification_token
  end

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/misspelt-state-names-declared-ones"
  test "a misspelt state fails the compile, naming the example, the state and the declared ones" do
    assert {:error, message} =
             compile("{Lagrange.Hosting.Routing.DomainRegistration, :read}", """
               example :registered do
                 given registration: :pending_custm
               end
             """)

    assert message =~ ":registered"
    assert message =~ ":pending_custm"
    assert message =~ ":pending_custom"
  end
end
