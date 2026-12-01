defmodule LagrangeTestKit.MountedHandResourcesTest do
  @moduledoc """
  A hand suite over some resources of a domain leaves the mount the others (`testing/FR-1621`).
  The derived suites are stand-ins that record the options the mount hands them.
  """
  # protects: testing/FR-1621 - a hand suite's resources: covers only those resources; the mount runs the rest
  # Sync: defines stand-in Lagrange.Examples modules for the node
  use ExUnit.Case, async: false

  setup_all do
    resource = fn name ->
      """
      defmodule HandResourcesFixture.#{name} do
        use Ash.Resource, domain: HandResourcesFixture.Domain, data_layer: Ash.DataLayer.Ets

        attributes do
          uuid_primary_key(:id)
        end

        actions do
          defaults([:read])
        end
      end
      """
    end

    Code.compile_string("""
    #{resource.("A")}
    #{resource.("B")}
    #{resource.("C")}

    defmodule HandResourcesFixture.Domain do
      use Ash.Domain, validate_config_inclusion?: false

      resources do
        resource(HandResourcesFixture.A)
        resource(HandResourcesFixture.B)
        resource(HandResourcesFixture.C)
      end
    end

    defmodule Lagrange.Examples.Domain do
      defmacro __using__(opts) do
        :persistent_term.put({__MODULE__, __CALLER__.module}, opts)
        nil
      end
    end

    defmodule Lagrange.Examples.Matrix do
      defmacro __using__(opts) do
        :persistent_term.put({__MODULE__, __CALLER__.module}, opts)
        nil
      end
    end

    defmodule Lagrange.Examples.Product do
      def sandbox(_product, _tags), do: :ok
    end
    """)

    on_exit(fn ->
      for module <- [
            Lagrange.Examples.Domain,
            Lagrange.Examples.Matrix,
            Lagrange.Examples.Product,
            HandResourcesFixture.Domain,
            HandResourcesFixture.A,
            HandResourcesFixture.B,
            HandResourcesFixture.C
          ] do
        :code.purge(module)
        :code.delete(module)
      end
    end)

    :ok
  end

  setup %{tmp_dir: dir} do
    on_exit(fn ->
      for {{suite, caller} = key, _} <- :persistent_term.get(),
          suite in [Lagrange.Examples.Domain, Lagrange.Examples.Matrix] do
        :persistent_term.erase(key)
        :code.purge(caller)
        :code.delete(caller)
      end
    end)

    {:ok, dir: dir}
  end

  defp hand(dir, name, body) do
    path = Path.join(dir, "#{name}_test.exs")

    File.write!(path, """
    defmodule Hand.#{name}Test do
      use ExUnit.Case
      #{body}
    end
    """)

    path
  end

  defp options(suite, domain),
    do:
      :persistent_term.get(
        {suite, Module.concat([LagrangeTestKit.Mounted, inspect(suite), domain])}
      )

  @domain HandResourcesFixture.Domain

  @tag subject: "testing/FR-1621/a-hand-matrix-leaves-uncovered-resources-to-the-mount"
  @tag tmp_dir: true
  test "a hand matrix over two resources leaves the third to the mount", %{dir: dir} do
    file =
      hand(
        dir,
        "Two",
        "use Lagrange.Examples.Matrix, domain: HandResourcesFixture.Domain, resources: [HandResourcesFixture.A, HandResourcesFixture.B]"
      )

    LagrangeTestKit.Mounted.mount!(domains: [@domain], files: [file])

    assert options(Lagrange.Examples.Matrix, @domain)[:resources] == [HandResourcesFixture.C]
    assert options(Lagrange.Examples.Domain, @domain)[:resources] == nil
  end

  @tag subject: "testing/FR-1621/a-hand-matrix-over-the-domain-mounts-none"
  @tag tmp_dir: true
  test "a hand matrix over the whole domain mounts no matrix", %{dir: dir} do
    file =
      hand(dir, "Whole", "use Lagrange.Examples.Matrix, domain: HandResourcesFixture.Domain")

    LagrangeTestKit.Mounted.mount!(domains: [@domain], files: [file])

    assert_raise ArgumentError, fn -> options(Lagrange.Examples.Matrix, @domain) end
    assert is_list(options(Lagrange.Examples.Domain, @domain))
  end

  @tag subject: "testing/FR-1621/hand-matrices-covering-every-resource-mount-none"
  @tag tmp_dir: true
  test "hand matrices over every resource between them mount none", %{dir: dir} do
    one =
      hand(
        dir,
        "One",
        "use Lagrange.Examples.Matrix, domain: HandResourcesFixture.Domain, resources: [HandResourcesFixture.A, HandResourcesFixture.B]"
      )

    two =
      hand(
        dir,
        "Three",
        "use Lagrange.Examples.Matrix, domain: HandResourcesFixture.Domain, resources: [HandResourcesFixture.C]"
      )

    LagrangeTestKit.Mounted.mount!(domains: [@domain], files: [one, two])

    assert_raise ArgumentError, fn -> options(Lagrange.Examples.Matrix, @domain) end
  end
end
