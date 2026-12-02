defmodule Lagrange.Examples.DerivedInputsTest do
  @moduledoc """
  `verification/FR-9121`, `FR-9122`, `FR-9123`: the generated base builds a real version for a
  `version_id` argument, leaves an optional reference unset, and keeps a uuid identity key whole.
  """
  # protects: verification/FR-9121, verification/FR-9122, verification/FR-9123
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Generated, Generator}

  @fx "Lagrange.Examples.DerivedInputsTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.NoteVersion do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:version_source_id, :uuid, allow_nil?: false, public?: true)
          attribute(:title, :string, public?: true)
        end

        actions do
          defaults([:read, create: [:version_source_id, :title]])
        end
      end

      defmodule #{@fx}.WriteVersion do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          Ash.Changeset.after_action(changeset, fn _changeset, note ->
            Ash.create!(#{@fx}.NoteVersion, %{version_source_id: note.id, title: note.title},
              authorize?: false
            )

            {:ok, note}
          end)
        end
      end

      defmodule #{@fx}.KnownVersion do
        use Ash.Resource.Validation
        require Ash.Query

        def validate(changeset, _opts, _context) do
          id = Ash.Changeset.get_argument(changeset, :version_id)
          source = changeset.data.id

          found =
            id && source &&
              #{@fx}.NoteVersion
              |> Ash.Query.filter(id == ^id and version_source_id == ^source)
              |> Ash.read_one(authorize?: false)

          case found do
            {:ok, %{}} -> :ok
            _other -> {:error, field: :version_id, message: "version not found"}
          end
        end
      end

      defmodule #{@fx}.Note do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:title, :string, allow_nil?: false, public?: true)
        end

        relationships do
          has_many(:versions, #{@fx}.NoteVersion,
            destination_attribute: :version_source_id,
            public?: true
          )
        end

        actions do
          defaults([:read])

          update :rename do
            require_atomic?(false)
            accept([:title])
            change(#{@fx}.WriteVersion)
          end

          update :restore_version do
            require_atomic?(false)
            argument(:version_id, :uuid, allow_nil?: false, public?: true)
            validate(#{@fx}.KnownVersion)
          end
        end
      end

      defmodule #{@fx}.Store do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:name, :string, public?: true)
        end

        actions do
          defaults([:read, create: [:tenant_id, :name]])
        end
      end

      defmodule #{@fx}.SameStore do
        use Ash.Resource.Validation

        def validate(changeset, _opts, _context) do
          store_id = Ash.Changeset.get_attribute(changeset, :store_id)

          case Ash.Changeset.get_argument_or_attribute(changeset, :parent_id) do
            nil ->
              :ok

            parent_id ->
              case Ash.get(#{@fx}.Bin, parent_id, authorize?: false) do
                {:ok, %{store_id: ^store_id}} -> :ok
                _other -> {:error, field: :parent_id, message: "is a bin of another store"}
              end
          end
        end
      end

      defmodule #{@fx}.Bin do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:code, :string, allow_nil?: false, public?: true)
        end

        relationships do
          belongs_to(:store, #{@fx}.Store,
            allow_nil?: false,
            public?: true,
            attribute_writable?: true
          )

          belongs_to(:parent, #{@fx}.Bin, public?: true, attribute_writable?: true)
        end

        identities do
          identity(:unique_code, [:tenant_id, :store_id, :code], pre_check_with: #{@fx}.Domain)
        end

        actions do
          defaults([:read])

          create :create do
            accept([:tenant_id, :store_id, :parent_id, :code])
            validate(#{@fx}.SameStore)
          end

          create :nest do
            accept([:tenant_id, :store_id, :parent_id, :code])
            require_attributes([:parent_id])
          end

          update :move do
            require_atomic?(false)
            argument(:parent_id, :uuid, public?: true)
            change(set_attribute(:parent_id, arg(:parent_id)))
            validate(#{@fx}.SameStore)
          end
        end
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Note, #{@fx}.Bin],
          product: Lagrange.Resource.Test.ExamplesProduct,
          register: false
      end
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp companion(resource, action),
    do: Module.concat([fx("Suite"), "#{@fx}.#{resource}" |> String.replace(".", ""), action])

  @tag scenario: "verification/FR-9121/S1"
  test "the base of a restore action restores a version the row really has" do
    companion = companion("Note", "RestoreVersion")
    Generated.forget(companion)

    assert Generated.outcome(companion, %{}) == :ok
    assert :ok = Domain.run(companion, :generated, %{})
  end

  @tag scenario: "verification/FR-9122/S1"
  test "the base leaves an optional reference unset" do
    for action <- [:create, :move] do
      values = Generated.values(fx("Bin"), action)

      refute Keyword.has_key?(values.given, :parent), "#{action} seeds a parent"
      refute Map.has_key?(values.input, :parent_id), "#{action} names a parent"
    end

    assert :ok = Domain.run(companion("Bin", "Create"), :generated, %{})
    assert :ok = Domain.run(companion("Bin", "Move"), :generated, %{})
  end

  @tag scenario: "verification/FR-9122/S2"
  test "the base still seeds a reference the action requires" do
    values = Generated.values(fx("Bin"), :nest)

    assert {_bin, %{}} = Keyword.fetch!(values.given, :parent)
    assert {_store, %{}} = Keyword.fetch!(values.given, :store)
    assert values.input.parent_id == {:given, :parent, :id}
    assert values.input.store_id == {:given, :store, :id}
  end

  @tag scenario: "verification/FR-9123/S1"
  test "a unique row keeps its uuid identity keys whole" do
    tenant_id = Ash.UUID.generate()
    store_id = Ash.UUID.generate()

    row = Generator.unique(%{tenant_id: tenant_id, store_id: store_id, code: "A1"}, fx("Bin"))

    assert row.tenant_id == tenant_id
    assert row.store_id == store_id
    assert {:ok, _uuid} = Ash.Type.cast_input(Ash.Type.UUID, row.store_id, [])
    assert row.code != "A1"
    assert String.starts_with?(row.code, "A1-")
  end
end
