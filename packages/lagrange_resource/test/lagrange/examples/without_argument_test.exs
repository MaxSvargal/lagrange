defmodule Lagrange.Examples.WithoutArgumentTest do
  @moduledoc "`verification/FR-1589`: a read runs without each argument its filter or preparation reads."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.WithoutArgumentTest.Fx"
  @item :"without_argument/item_id"
  @owner :"without_argument/owner_id"

  defp packaging(name, guard?) do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

      ets do
        private?(true)
      end

      multitenancy do
        strategy(:attribute)
        attribute(:tenant_id)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:item_id, :uuid, public?: true)
        attribute(:name, :string, public?: true)
      end

      actions do
        defaults([:read])

        read :for_item do
          argument(:item_id, :uuid, allow_nil?: false)
          prepare({#{@fx}.ForItem, guard?: #{guard?}})
        end
      end
    end
    """
  end

  defp suite(name, resource) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{resource}],
        product: #{@fx}.FilterProduct,
        derive: [:without_argument],
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "PackagingSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      # RESHER's `Packaging.for_item` before `416594f5` (guard? false) and after it.
      defmodule #{@fx}.ForItem do
        use Ash.Resource.Preparation
        require Ash.Query

        def prepare(query, opts, _context) do
          item_id = Ash.Query.get_argument(query, :item_id)

          if is_nil(item_id) and opts[:guard?],
            do: Ash.Query.filter(query, false),
            else: Ash.Query.filter(query, item_id == ^item_id)
        end
      end

      # Drops the owner filter when no owner is given.
      defmodule #{@fx}.Mine do
        use Ash.Resource.Preparation
        require Ash.Query

        def prepare(query, _opts, _context) do
          case Ash.Query.get_argument(query, :owner_id) do
            nil -> query
            owner_id -> Ash.Query.filter(query, owner_id == ^owner_id)
          end
        end
      end

      # Errors on a read without an owner, as a broken preparation would.
      defmodule #{@fx}.Refuse do
        use Ash.Resource.Preparation

        def prepare(query, _opts, _context) do
          case Ash.Query.get_argument(query, :owner_id) do
            nil -> Ash.Query.add_error(query, field: :owner_id, message: "no owner")
            _owner_id -> query
          end
        end
      end

      defmodule #{@fx}.BrokenBox do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        multitenancy do
          strategy(:attribute)
          attribute(:tenant_id)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read])

          read :mine do
            argument(:owner_id, :uuid)
            prepare(#{@fx}.Refuse)
          end
        end
      end

      defmodule #{@fx}.Box do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        multitenancy do
          strategy(:attribute)
          attribute(:tenant_id)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:owner_id, :uuid, public?: true)
        end

        actions do
          defaults([:read])

          read :mine do
            argument(:owner_id, :uuid)
            prepare(#{@fx}.Mine)
          end
        end
      end

      defmodule #{@fx}.Shelf do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        multitenancy do
          strategy(:attribute)
          attribute(:tenant_id)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:label, :string, public?: true)
          attribute(:owner_id, :uuid, public?: true)
        end

        actions do
          defaults([:read])

          read :latest do
            argument(:label, :string, allow_nil?: false)
            argument(:owner_id, :uuid)

            filter(
              expr(label == ^arg(:label) and (is_nil(^arg(:owner_id)) or owner_id == ^arg(:owner_id)))
            )
          end
        end
      end

      #{packaging("Packaging", false)}
      #{packaging("GuardedPackaging", true)}

      defmodule #{@fx}.FilterProduct do
        @behaviour Lagrange.Examples.Product
        alias Lagrange.Resource.Test.ExamplesProduct, as: P
        defdelegate tenant(opts), to: P
        defdelegate actor(kind, tenant), to: P
        defdelegate tenant_state(tenant, state), to: P
        defdelegate actor_kinds, to: P
        defdelegate tenant_states, to: P
        defdelegate member, to: P
        defdelegate scope(tenant, actor), to: P
        defdelegate probe_tenant, to: P

        def filter_arguments,
          do: [
            {#{@fx}.Packaging, :for_item, :item_id},
            {#{@fx}.GuardedPackaging, :for_item, :item_id}
          ]
      end

      #{suite("PackagingSuite", "Packaging")}
      #{suite("GuardedSuite", "GuardedPackaging")}
      #{suite("BoxSuite", "Box")}
      #{suite("BrokenSuite", "BrokenBox")}
      #{suite("ShelfSuite", "Shelf")}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp companion(suite, resource, action),
    do:
      Module.concat([
        fx(suite),
        "#{@fx}.#{resource}" |> String.replace(".", ""),
        Macro.camelize("#{action}")
      ])

  defp names(companion), do: Enum.map(Info.examples(companion), & &1.name)

  @tag scenario: "verification/FR-1589/S1"
  test "a missing argument compared with nil fails through Ash.can? with no arguments" do
    companion = companion("PackagingSuite", "Packaging", :for_item)
    assert @item in names(companion)

    error =
      assert_raise ExUnit.AssertionError, fn -> Domain.run(companion, @item, %{}) end

    assert error.message =~ "Packaging.for_item/#{@item}"
    assert error.message =~ ":item_id"
    assert error.message =~ "Comparing values with `nil`"
  end

  @tag scenario: "verification/FR-1589/S2"
  test "a missing optional filter that returns every row fails naming the rows" do
    companion = companion("BoxSuite", "Box", :mine)
    assert @owner in names(companion)

    error =
      assert_raise ExUnit.AssertionError, fn -> Domain.run(companion, @owner, %{}) end

    assert error.message =~ "Box.mine/#{@owner}"
    assert error.message =~ "rows no single :owner_id selects"
    assert error.message =~ "owner_id: "
  end

  @tag scenario: "verification/FR-1589/S3"
  test "a read that selects nothing without its argument passes" do
    companion = companion("GuardedSuite", "GuardedPackaging", :for_item)
    assert @item in names(companion)
    assert :ok = Domain.run(companion, @item, %{})
  end

  # guards: a read without its optional argument passes on an error, as if it selected nothing.
  @tag subject: "verification/FR-1589/a-read-that-errors-without-its-argument-fails"
  test "a read that errors without its optional argument fails" do
    companion = companion("BrokenSuite", "BrokenBox", :mine)
    assert @owner in names(companion)

    error =
      assert_raise ExUnit.AssertionError, fn -> Domain.run(companion, @owner, %{}) end

    assert error.message =~ "BrokenBox.mine/#{@owner}"
    assert error.message =~ "the read without the argument did not pass"
  end

  # guards: kit-1201d - leaving one optional argument out also dropped the read's required ones,
  # so a read with a required argument failed on that one (kernel's `ExportRun.latest`).
  @tag subject: "verification/FR-1589/the-other-required-arguments-are-kept"
  test "a read left without one optional argument keeps its other required arguments" do
    companion = companion("ShelfSuite", "Shelf", :latest)
    assert @owner in names(companion)
    refute :"without_argument/label" in names(companion)
    assert :ok = Domain.run(companion, @owner, %{})
  end
end
