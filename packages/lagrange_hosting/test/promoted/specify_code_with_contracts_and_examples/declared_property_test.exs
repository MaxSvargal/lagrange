# Promoted from openspec/changes/specify-code-with-contracts-and-examples/contract/declared_property_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Hosting.Promoted.SpecifyCodeWithContractsAndExamples.DeclaredPropertyTest do
  @moduledoc "The product's domain registration holds its sequence property."
  # guards: unstated -- the domain registration's writes hold its sequence property in any order
  use Lagrange.Platform.DataCase, async: true

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration"
  test "the registration's sequence property holds on any order of its writes" do
    Lagrange.Examples.Sequence.resource(Lagrange.Hosting.Routing.DomainRegistration, %{
      file: __ENV__.file,
      line: 1
    })
  end
end
