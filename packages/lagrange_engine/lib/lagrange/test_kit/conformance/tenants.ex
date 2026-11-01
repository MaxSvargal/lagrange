if Mix.env() == :test do
  defmodule Lagrange.Engine.Tenants.Conformance do
    @moduledoc """
    The suite every `Lagrange.Engine.Tenants` adapter is held to
    (`verification/FR-037`):

        use MyApp.DataCase, async: true
        use Lagrange.Engine.Tenants.Conformance, adapter: MyTenants
    """
    @moduledoc tier: :internal

    defmacro __using__(opts) do
      quote bind_quoted: [opts: opts] do
        @adapter Keyword.fetch!(opts, :adapter)

        describe "tenants conformance (#{inspect(@adapter)})" do
          @tag subject: "Lagrange.Engine.Tenants#behaviour/#{inspect(@adapter)}"
          test "declares the tenants behaviour" do
            behaviours = Keyword.get_values(@adapter.module_info(:attributes), :behaviour)
            assert Lagrange.Engine.Tenants in List.flatten(behaviours)
          end

          @tag subject: "Lagrange.Engine.Tenants#ensure/#{inspect(@adapter)}"
          test "an ensured tenant is read back, active, and ensured again unchanged" do
            id = Ash.UUIDv7.generate()
            name = "Conformance #{System.unique_integer([:positive])}"

            assert ^id = @adapter.ensure(id, name)
            assert {:ok, %{id: ^id, name: ^name}} = @adapter.fetch(id)
            assert %{name: ^name} = @adapter.fetch!(id, [:name])
            assert id in @adapter.active()
            assert @adapter.active?(id)

            assert ^id = @adapter.ensure(id, "Renamed")
            assert {:ok, %{name: ^name}} = @adapter.fetch(id)
          end

          @tag subject: "Lagrange.Engine.Tenants#unknown/#{inspect(@adapter)}"
          test "an unknown tenant or operator is refused" do
            assert {:error, _} = @adapter.fetch(Ash.UUIDv7.generate())
            refute @adapter.active?(Ash.UUIDv7.generate())
            assert {:error, _} = @adapter.operator(Ash.UUIDv7.generate())

            assert {:error, _} =
                     @adapter.operator_by_email(
                       "nobody-#{System.unique_integer()}@lagrange.invalid"
                     )
          end
        end
      end
    end
  end
end
