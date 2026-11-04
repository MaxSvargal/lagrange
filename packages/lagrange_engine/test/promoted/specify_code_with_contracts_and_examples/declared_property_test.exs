# Promoted from openspec/changes/specify-code-with-contracts-and-examples/contract/declared_property_test.exs.
# A scenario test stops running the day its change is archived.

unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.DeclaredPropertyTest do
  @moduledoc """
  `verification/FR-016`, `verification/FR-017` and `verification/FR-019`:
  the property each verified action derives, its draws from the resource's
  declarations, the run profile's lint, and a failure printed as a ready
  example.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Examples.{Generator, RunsLint}
  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  defp draft(validation) do
    assert {:ok, _} = Fixtures.ensure(:note)
    name = Fixtures.unique("Draft")

    assert {:ok, _} =
             Fixtures.compile("""
             defmodule #{name} do
               use Ash.Resource,
                 domain: __FX__.Domain,
                 data_layer: Ash.DataLayer.Ets,
                 authorizers: [Ash.Policy.Authorizer],
                 extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

               ets do
                 private?(true)
               end

               tenant_isolation do
                 isolated?(true)
               end

               attributes do
                 uuid_primary_key(:id)
                 attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
                 attribute(:body, :string, allow_nil?: false, public?: true)

                 attribute(:status, :atom,
                   allow_nil?: false,
                   default: :draft,
                   public?: true,
                   constraints: [one_of: [:draft, :final]]
                 )
               end

               actions do
                 defaults([:read, create: [:tenant_id, :body, :status]])

                 update :edit do
                   require_atomic?(false)
                   accept([:body])
                   #{validation}
                 end
               end

               policies do
                 policy always() do
                   authorize_if(expr(tenant_id == ^context(:tenant_id)))
                 end
               end

               verification do
                 outcomes(:edit, [:ok, :forbidden])
               end
             end
             """)

    Module.concat([name])
  end

  defp companion(resource, examples) do
    name = Fixtures.unique("DraftExamples")

    assert {:ok, _} =
             Fixtures.compile("""
             defmodule #{name} do
               use Lagrange.Examples, for: {#{inspect(resource)}, :edit}, register: false

             #{examples}
             end
             """)

    Module.concat([name])
  end

  defp run!(companion, key) do
    test = Fixtures.test_for(companion, key)
    assert test, "the companion holds a test tagged subject: #{key}"

    apply(companion, test.name, [
      %{module: companion, test: test.name, file: __ENV__.file, line: 1}
    ])
  end

  @written """
    example :edits do
      given draft: {__DRAFT__, body: "first"}
      on :draft
      input body: "second"
    end
  """

  defp written(resource), do: String.replace(@written, "__DRAFT__", inspect(resource))

  @tag scenario: "verification/FR-016/S1"
  test "a verified action carries a derived property that holds on its declared outcomes" do
    resource = draft("")
    companion = companion(resource, written(resource))

    assert Fixtures.test_for(companion, "#{inspect(resource)}.edit/any_input").tags.property
    run!(companion, "#{inspect(resource)}.edit/any_input")
  end

  @tag scenario: "verification/FR-016/S2"
  test "an undeclared outcome fails the derived property, naming it" do
    resource = draft("validate(string_length(:body, max: 0))")
    companion = companion(resource, written(resource))

    error =
      assert_raise ExUnit.AssertionError, fn ->
        run!(companion, "#{inspect(resource)}.edit/any_input")
      end

    assert error.message =~ "#{inspect(resource)}.edit/any_input"
    assert error.message =~ "{:invalid, :body}"
    assert error.message =~ "not one of [:ok, :forbidden]"
  end

  @tag scenario: "verification/FR-017/S1"
  test "a row drawn from the resource's declarations keeps its types and constraints" do
    resource = draft("")

    for row <- Enum.take(Generator.row(resource), 50) do
      assert is_binary(row.body) and String.trim(row.body) != ""
      assert row.status in [:draft, :final]
    end
  end

  @tag scenario: "verification/FR-019/S1"
  test "a new bare max_runs: literal is counted, a commented one is not" do
    source = File.read!(Path.join(__DIR__, "fixtures/runs_lint.snippet"))

    assert RunsLint.bare(source) == [1]
  end

  @tag scenario: "verification/FR-019/S2"
  test "a failing property prints an example that, pasted, fails the same way" do
    resource = draft("validate(string_length(:body, max: 0))")
    companion = companion(resource, written(resource))

    error =
      assert_raise ExUnit.AssertionError, fn ->
        run!(companion, "#{inspect(resource)}.edit/any_input")
      end

    [_, block] = Regex.run(~r/\n(example :any_input_\d+ do\n.*?\nend)\n/s, error.message)
    pasted = companion(resource, block)
    [_, name] = Regex.run(~r/example (:any_input_\d+)/, block)
    key = "#{inspect(resource)}.edit/#{String.trim_leading(name, ":")}"

    replay = assert_raise ExUnit.AssertionError, fn -> run!(pasted, key) end
    assert replay.message =~ "{:invalid, :body}"
  end
end
