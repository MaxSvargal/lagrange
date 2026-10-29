# Promoted from openspec/changes/specify-code-with-contracts-and-examples/contract/given_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Hosting.Promoted.SpecifyCodeWithContractsAndExamples.GivenTest do
  @moduledoc """
  A given domain registration is built with its environment and project in
  the example's tenant.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Hosting.{Environment, Project}
  alias Lagrange.Hosting.Routing.DomainRegistration

  defp compile!(subject, examples) do
    name = unique("GivenExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: #{subject}, register: false

    #{examples}
    end
    """

    assert {:ok, _} = compile(source)
    Module.concat([name])
  end

  defp compile(source) do
    {:ok, source |> Code.compile_string() |> Enum.map(&elem(&1, 0))}
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp unique(stem),
    do:
      "Lagrange.Hosting.Promoted.SpecifyCodeWithContractsAndExamples.Fx.#{stem}#{System.unique_integer([:positive])}"

  @tag subject: "Lagrange.Hosting.Routing.DomainRegistration/given-builds-parents-in-tenant"
  test "a given registration is built with its environment and project in the example's tenant" do
    hostname = "given-#{System.unique_integer([:positive])}.example.com"

    companion =
      compile!("{Lagrange.Hosting.Routing.DomainRegistration, :read}", """
        example :registered do
          given registration: {Lagrange.Hosting.Routing.DomainRegistration, hostname: "#{hostname}"}
        end

        example :stranger do
          given registration: {Lagrange.Hosting.Routing.DomainRegistration, hostname: "other-#{hostname}"}
          actor :other_tenant
          expect []
        end
      """)

    built = Lagrange.Examples.build_given(companion, :registered)

    registration = built.registration
    assert registration.hostname == hostname
    assert Ash.get!(DomainRegistration, registration.id, authorize?: false).hostname == hostname

    assert registration.tenant_id == built.tenant.id
    assert Lagrange.Scope.tenant_id(built.scope) == built.tenant.id

    environment = Ash.get!(Environment, registration.environment_id, authorize?: false)
    assert environment.owner_ref == built.tenant.id

    project = Ash.get!(Project, environment.project_id, authorize?: false)
    assert project.owner_ref == built.tenant.id
  end
end
