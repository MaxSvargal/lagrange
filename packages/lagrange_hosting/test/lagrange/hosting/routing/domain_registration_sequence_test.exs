defmodule Lagrange.Hosting.Routing.DomainRegistrationSequenceTest do
  @moduledoc """
  `verification/FR-018` on `routing/custom-domain-authorized-only-when-verified`:
  any order of a registration's writes moves it only along its declared
  transitions.
  """
  use Lagrange.Platform.DataCase, async: true
  use ExUnitProperties

  alias Lagrange.Examples.Sequence
  alias Lagrange.Hosting.Routing.DomainRegistration

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/sequence"
  property "any order of writes keeps the row on its declared transitions", context do
    Sequence.resource(DomainRegistration, context)
  end
end
