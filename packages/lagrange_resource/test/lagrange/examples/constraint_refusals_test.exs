defmodule Lagrange.Examples.ConstraintRefusalsTest do
  @moduledoc "`verification/FR-1235`: refusals derived from constraints and identities, and read-backs."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Info}

  @fx "Lagrange.Examples.ConstraintRefusalsTest.Fx"

  defp doc(name, opts) do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true, constraints: [max_length: 80])
        attribute(:name, :string, allow_nil?: false, public?: true)
        attribute(:note, :string, allow_nil?: false, public?: true)
        attribute(:copies, :integer, public?: true, constraints: [min: 1, max: 500])
        #{Keyword.get(opts, :attributes, "")}
      end

      identities do
        #{identity(Keyword.get(opts, :eager, true))}
      end

      actions do
        defaults([:read])

        create :create do
          accept([:tenant_id, :title, :name, :note, :copies])
          #{Keyword.get(opts, :create, "")}
        end

        create :stamp do
          accept([:tenant_id, :title, :name])
          argument(:code, #{@fx}.EvenCode, constraints: [even?: true])
        end

        update :update do
          require_atomic?(false)
          accept([:title, :note])
          #{Keyword.get(opts, :update, "")}
        end

        #{Keyword.get(opts, :actions, "")}
      end
    end
    """
  end

  defp identity(true),
    do: "identity(:unique_title, [:title], eager_check?: true, pre_check_with: #{@fx}.Domain)"

  defp identity(false), do: "identity(:unique_title, [:title])"

  defp suite(name, resource, product) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{resource}],
        product: #{product},
        derive: [:constraints, :identities, :read_back],
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "DocSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.EvenCode do
        use Ash.Type

        @constraints [even?: [type: :boolean, default: false]]
        def constraints, do: @constraints
        def storage_type(_constraints), do: :integer
        def cast_input(value, _constraints), do: Ash.Type.cast_input(:integer, value, [])
        def cast_stored(value, _constraints), do: {:ok, value}
        def dump_to_native(value, _constraints), do: {:ok, value}
        def generator(_constraints), do: StreamData.constant(2)

        def apply_constraints(value, constraints) do
          if constraints[:even?] and rem(value, 2) == 1,
            do: {:error, "must be even"},
            else: {:ok, value}
        end
      end

      defmodule #{@fx}.Swallow do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          %{changeset | errors: [], valid?: true}
          |> Ash.Changeset.force_change_attribute(:title, "replaced")
        end
      end

      defmodule #{@fx}.DropNote do
        use Ash.Resource.Change
        def change(changeset, _opts, _context), do: Ash.Changeset.clear_change(changeset, :note)
      end

      defmodule #{@fx}.ShortNote do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          case Ash.Changeset.get_attribute(changeset, :note) do
            note when is_binary(note) ->
              Ash.Changeset.force_change_attribute(changeset, :note, String.slice(note, 0, 3))

            _other ->
              changeset
          end
        end
      end

      defmodule #{@fx}.NilCode do
        use Ash.Type

        def storage_type(_constraints), do: :integer
        def cast_input(value, _constraints), do: Ash.Type.cast_input(:integer, value, [])
        def cast_stored(value, _constraints), do: {:ok, value}
        def dump_to_native(value, _constraints), do: {:ok, value}
        def generator(_constraints), do: StreamData.constant(nil)
      end

      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.LocalizedProduct do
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

        def locales, do: ["en", "ru"]

        @catalog %{
          {"is required", "en"} => "is required",
          {"length must be less than or equal to %{max}", "en"} => "too long",
          {"length must be less than or equal to %{max}", "ru"} => "slishkom dlinno"
        }

        def translate(msgid, _vars, locale), do: Map.get(@catalog, {msgid, locale})
      end

      #{doc("Doc", [])}
      #{doc("TruncatingDoc", create: "change(#{@fx}.Swallow)")}
      #{doc("LooseDoc", eager: false)}
      #{doc("DroppingDoc", update: "change(#{@fx}.DropNote)")}
      #{doc("ShortDoc", update: "change(#{@fx}.ShortNote)")}

      #{doc("BlankDoc",
      attributes: "attribute(:mark, #{@fx}.NilCode, public?: true)",
      actions: """
      update :mark do
        require_atomic?(false)
        accept([:mark])
      end

      update :retitle do
        require_atomic?(false)
        accept([:title])
        change(set_attribute(:title, "fixed"))
      end
      """)}

      defmodule #{@fx}.KeylessDoc do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        resource do
          require_primary_key?(false)
        end

        ets do
          private?(true)
        end

        attributes do
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:title, :string, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read])

          create :create do
            accept([:tenant_id, :title])
          end
        end
      end

      #{suite("DocSuite", "Doc", "Lagrange.Resource.Test.ExamplesProduct")}
      #{suite("KeylessSuite", "KeylessDoc", "Lagrange.Resource.Test.ExamplesProduct")}
      #{suite("ShortSuite", "ShortDoc", "Lagrange.Resource.Test.ExamplesProduct")}
      #{suite("BlankSuite", "BlankDoc", "Lagrange.Resource.Test.ExamplesProduct")}
      #{suite("LocalizedSuite", "Doc", "#{@fx}.LocalizedProduct")}
      #{suite("TruncatingSuite", "TruncatingDoc", "Lagrange.Resource.Test.ExamplesProduct")}
      #{suite("LooseSuite", "LooseDoc", "Lagrange.Resource.Test.ExamplesProduct")}
      #{suite("DroppingSuite", "DroppingDoc", "Lagrange.Resource.Test.ExamplesProduct")}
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

  @tag subject: "verification/FR-1235/a-sound-resource-passes-its-refusals"
  test "the sound resource passes every derived refusal and read-back" do
    for action <- [:create, :update] do
      companion = companion("DocSuite", "Doc", action)

      for %{name: name} = meta <- Info.examples(companion),
          meta[:run] != nil or name == :generated do
        # Each example runs in a process of its own, as each test does: the ETS
        # table is private to its process.
        result = fn -> Domain.run(companion, name, %{}) end |> Task.async() |> Task.await(60_000)
        assert result == :ok, inspect(name)
      end
    end

    assert :"title/max_length" in names(companion("DocSuite", "Doc", :create))
    assert :"copies/min" in names(companion("DocSuite", "Doc", :create))
    assert :"unique_title/duplicate" in names(companion("DocSuite", "Doc", :create))
    assert :read_back in names(companion("DocSuite", "Doc", :update))
  end

  @tag scenario: "verification/FR-1235/S1"
  test "a change that swallows the length refusal fails the derived example" do
    companion = companion("TruncatingSuite", "TruncatingDoc", :create)

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Domain.run(companion, :"title/max_length", %{})
      end

    assert error.message =~ "/title/max_length"
    assert error.message =~ "invalid error on :title"
    assert error.message =~ "a written row"
  end

  @tag scenario: "verification/FR-1235/S2"
  test "a refusal message missing in one locale fails for that locale" do
    companion = companion("LocalizedSuite", "Doc", :create)
    assert :ok = Domain.run(companion, :"title/max_length", %{})

    error =
      assert_raise ExUnit.AssertionError, fn -> Domain.run(companion, :"name/required", %{}) end

    assert error.message =~ "no message in ru"
    assert error.message =~ ~s(msgid "is required")
  end

  @tag scenario: "verification/FR-1235/S3"
  test "a constraint no value can break is in the summary and fails nothing" do
    suite = fx("DocSuite")
    key = Info.key({fx("Doc"), :stamp}, :code)

    assert {^key, reason} = List.keyfind(suite.__lagrange_skipped__(), key, 0)
    assert reason =~ "even?"
    companion = companion("DocSuite", "Doc", :stamp)
    refute Enum.any?(names(companion), &(Atom.to_string(&1) =~ "code/"))
  end

  @tag scenario: "verification/FR-1235/S4"
  test "an identity no longer enforced fails the derived duplicate" do
    companion = companion("LooseSuite", "LooseDoc", :create)

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Domain.run(companion, :"unique_title/duplicate", %{})
      end

    assert error.message =~ "identity :unique_title"
    assert error.message =~ "2 rows hold its values"
  end

  @tag scenario: "verification/FR-1235/S5"
  test "a value the update drops fails the read-back" do
    companion = companion("DroppingSuite", "DroppingDoc", :update)

    error = assert_raise ExUnit.AssertionError, fn -> Domain.run(companion, :read_back, %{}) end
    assert error.message =~ ":note: input"
    assert error.message =~ ", read "
  end

  # guards: a read-back of one smallest draw passes a change that keeps only short values.
  @tag subject: "verification/FR-1235/a-read-back-draws-the-gate-s-run-count"
  test "the read-back writes the gate's run count of draws, so a value cut short fails" do
    companion = companion("ShortSuite", "ShortDoc", :update)

    error = assert_raise ExUnit.AssertionError, fn -> Domain.run(companion, :read_back, %{}) end
    assert error.message =~ ":note: input"
  end

  # guards: a read-back with no written value to compare passes vacuously.
  @tag subject: "verification/FR-1235/a-read-back-that-compares-nothing-fails"
  test "a read-back that compares no written value fails" do
    companion = companion("BlankSuite", "BlankDoc", :mark)

    error = assert_raise ExUnit.AssertionError, fn -> Domain.run(companion, :read_back, %{}) end
    assert error.message =~ "compared nothing"
  end

  # guards: a read-back of an action that sets every attribute it accepts passes vacuously.
  @tag subject: "verification/FR-1235/a-read-back-with-nothing-to-compare-is-not-decided"
  test "an action that accepts only what it sets has no read-back and is named not decided" do
    companion = companion("BlankSuite", "BlankDoc", :retitle)
    refute :read_back in names(companion)

    key = Info.key({fx("BlankDoc"), :retitle}, :read_back)
    assert {^key, reason} = List.keyfind(fx("BlankSuite").__lagrange_skipped__(), key, 0)
    assert reason =~ "not decided"
  end

  # guards: a read-back of a resource with no primary key is dropped with no word.
  @tag subject: "verification/FR-1235/a-read-back-with-no-primary-key-is-not-decided"
  test "a resource with no primary key has no read-back and is named not decided" do
    refute :read_back in names(companion("KeylessSuite", "KeylessDoc", :create))

    key = Info.key({fx("KeylessDoc"), :create}, :read_back)
    assert {^key, reason} = List.keyfind(fx("KeylessSuite").__lagrange_skipped__(), key, 0)
    assert reason =~ "not decided"
    assert reason =~ "no primary key"
  end
end
