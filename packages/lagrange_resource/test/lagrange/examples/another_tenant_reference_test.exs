defmodule Lagrange.Examples.AnotherTenantReferenceTest do
  @moduledoc "`verification/FR-1588`: another tenant's row is refused as a reference on every create and update."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Domain, Info, Lock}

  @fx "Lagrange.Examples.AnotherTenantReferenceTest.Fx"
  @schedule :"another_tenant_reference/work_schedule_id"
  @parent :"another_tenant_reference/parent_id"

  # A department of a tenant: an accepted `work_schedule_id` onto another
  # tenant resource and a `parent_id` argument a change turns into a relation.
  defp department(name, guards) do
    create =
      case guards do
        :guarded ->
          """
          validate({#{@fx}.SameTenant, field: :work_schedule_id, resource: #{@fx}.WorkSchedule})
          validate({#{@fx}.SameTenant, field: :parent_id, resource: #{@fx}.#{name}})
          """

        :open ->
          ""

        :writing ->
          "change(#{@fx}.WriteThenRefuse)"
      end

    update =
      if guards == :guarded,
        do:
          "validate({#{@fx}.SameTenant, field: :work_schedule_id, resource: #{@fx}.WorkSchedule})",
        else: ""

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
        attribute(:name, :string, public?: true)
      end

      relationships do
        belongs_to(:work_schedule, #{@fx}.WorkSchedule, public?: true, attribute_writable?: true)
        belongs_to(:parent, #{@fx}.#{name}, public?: true)
      end

      actions do
        defaults([:read])

        create :create do
          accept([:name, :work_schedule_id])
          argument(:parent_id, :uuid, public?: true)
          change(set_attribute(:parent_id, arg(:parent_id)))
          #{create}
        end

        update :update do
          require_atomic?(false)
          accept([:name, :work_schedule_id])
          #{update}
        end
      end
    end
    """
  end

  defp suite(name, resource, product) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{resource}],
        product: #{product},
        derive: [:references],
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "GuardedSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.WorkSchedule do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        multitenancy do
          strategy(:attribute)
          attribute(:tenant_id)
          global?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:name, :string, public?: true)
        end

        actions do
          defaults([:read, create: [:name]])
        end
      end

      defmodule #{@fx}.SameTenant do
        use Ash.Resource.Validation

        def validate(changeset, opts, _context) do
          field = opts[:field]
          id = Ash.Changeset.get_argument_or_attribute(changeset, field)
          found = id && Ash.get(opts[:resource], id, tenant: changeset.tenant, authorize?: false)

          case found do
            nil -> :ok
            {:ok, _row} -> :ok
            _ -> {:error, field: field, message: "is not a row of this tenant"}
          end
        end
      end

      # Files the department under the schedule's own tenant, then refuses.
      defmodule #{@fx}.WriteThenRefuse do
        use Ash.Resource.Change

        def change(changeset, _opts, _context) do
          Ash.Changeset.before_action(changeset, fn changeset ->
            id = Ash.Changeset.get_attribute(changeset, :work_schedule_id)
            schedule = id && Ash.get!(#{@fx}.WorkSchedule, id, authorize?: false)

            if is_nil(schedule) or schedule.tenant_id == changeset.tenant do
              changeset
            else
              Ash.Seed.seed!(changeset.resource, %{tenant_id: schedule.tenant_id, name: "filed"})
              Ash.Changeset.add_error(changeset, field: :work_schedule_id, message: "is foreign")
            end
          end)
        end
      end

      defmodule #{@fx}.RefProduct do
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

        def references,
          do:
            for(
              name <- ~w(Department OpenDepartment WritingDepartment),
              resource = Module.concat(#{inspect(@fx)}, name),
              do: {resource, :create, :parent_id, resource}
            )
      end

      #{department("Department", :guarded)}
      #{department("OpenDepartment", :open)}
      #{department("WritingDepartment", :writing)}

      #{suite("GuardedSuite", "Department", "#{@fx}.RefProduct")}
      #{suite("OpenSuite", "OpenDepartment", "#{@fx}.RefProduct")}
      #{suite("WritingSuite", "WritingDepartment", "#{@fx}.RefProduct")}
      #{suite("PlainSuite", "Department", "Lagrange.Resource.Test.ExamplesProduct")}

      #{shifts()}
      #{suite("CodeSuite", "Roster", "#{@fx}.CodeProduct")}
      #{suite("CodeKeySuite", "Roster", "#{@fx}.CodeKeyProduct")}
      """)
    end

    :ok
  end

  # A roster names its shift by code, not by id: `shift_code` through a
  # `belongs_to` whose destination attribute is `code`, and a `backup_code`
  # argument the product lists. The shift guard forgets the tenant; the backup
  # guard does not.
  defp shifts do
    product = fn name, listed ->
      """
      defmodule #{@fx}.#{name} do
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

        def references, do: [#{listed}]
      end
      """
    end

    """
    defmodule #{@fx}.Shift do
      use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

      ets do
        private?(true)
      end

      multitenancy do
        strategy(:attribute)
        attribute(:tenant_id)
        global?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:code, :string, allow_nil?: false, public?: true, default: &Ash.UUID.generate/0)
      end

      actions do
        defaults([:read, create: [:code]])
      end
    end

    # A code names a shift: of any tenant (`own?: false`), or of this one.
    defmodule #{@fx}.KnownCode do
      use Ash.Resource.Validation
      require Ash.Query

      def validate(changeset, opts, _context) do
        field = opts[:field]
        code = Ash.Changeset.get_argument_or_attribute(changeset, field)
        tenant = if opts[:own?], do: changeset.tenant
        if is_nil(code) or known?(code, tenant),
          do: :ok,
          else: {:error, field: field, message: "names no shift"}
      end

      defp known?(code, tenant) do
        query = Ash.Query.filter(#{@fx}.Shift, code == ^code)
        Ash.read!(query, tenant: tenant, authorize?: false) != []
      end
    end

    defmodule #{@fx}.Roster do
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

      relationships do
        belongs_to :shift, #{@fx}.Shift do
          source_attribute(:shift_code)
          destination_attribute(:code)
          attribute_type(:string)
          public?(true)
          attribute_writable?(true)
        end
      end

      actions do
        defaults([:read])

        create :create do
          accept([:shift_code])
          argument(:backup_code, :string, public?: true)
          validate({#{@fx}.KnownCode, field: :shift_code, own?: false})
          validate({#{@fx}.KnownCode, field: :backup_code, own?: true})
        end
      end
    end

    #{product.("CodeProduct", "{#{@fx}.Roster, :create, :backup_code, #{@fx}.Shift}")}
    #{product.("CodeKeyProduct", "{#{@fx}.Roster, :create, :backup_code, #{@fx}.Shift, :code}")}
    """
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

  defp refused(suite, resource, action, name) do
    assert_raise ExUnit.AssertionError, fn ->
      Domain.run(companion(suite, resource, action), name, %{})
    end
  end

  @tag scenario: "verification/FR-1588/S1"
  test "an unguarded reference on create fails naming the attribute and the row written, also when the create writes in the other tenant and then refuses" do
    guarded = companion("GuardedSuite", "Department", :create)
    assert @schedule in names(guarded)
    assert :ok = Domain.run(guarded, @schedule, %{})

    error = refused("OpenSuite", "OpenDepartment", :create, @schedule)
    assert error.message =~ "OpenDepartment.create/#{@schedule}"
    assert error.message =~ ":work_schedule_id"
    assert error.message =~ "the row written"

    error = refused("WritingSuite", "WritingDepartment", :create, @schedule)
    assert error.message =~ ":work_schedule_id"
    assert error.message =~ "the other tenant"
    assert error.message =~ ~s(name: "filed")
  end

  @tag scenario: "verification/FR-1588/S2"
  test "an unguarded reference on update fails, and a guarded one leaves the row unchanged" do
    guarded = companion("GuardedSuite", "Department", :update)
    assert @schedule in names(guarded)
    assert :ok = Domain.run(guarded, @schedule, %{})

    error = refused("OpenSuite", "OpenDepartment", :update, @schedule)
    assert error.message =~ "OpenDepartment.update/#{@schedule}"
    assert error.message =~ "stored :work_schedule_id"
  end

  @tag scenario: "verification/FR-1588/S3"
  test "a reference argument the product names is derived and fails unguarded" do
    guarded = companion("GuardedSuite", "Department", :create)
    assert @parent in names(guarded)
    assert :ok = Domain.run(guarded, @parent, %{})
    refute @parent in names(companion("PlainSuite", "Department", :create))

    error = refused("OpenSuite", "OpenDepartment", :create, @parent)
    assert error.message =~ "OpenDepartment.create/#{@parent}"
    assert error.message =~ ":parent_id"
  end

  defp written(path, keys) do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_EXAMPLES_WRITE" => "1"})
    result = Lock.check(path, [fx("Department")], keys)
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_EXAMPLES_WRITE" => nil})
    result
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1588/S4"
  test "a reference argument the product stops listing fails through the lock", %{tmp_dir: tmp} do
    path = Path.join(tmp, "derived.lock")
    key = Info.key({fx("Department"), :create}, @parent)
    assert :ok = written(path, fx("GuardedSuite").__lagrange_keys__())
    assert File.read!(path) =~ key <> "\n"

    assert {:error, failures} =
             Lock.check(path, [fx("Department")], fx("PlainSuite").__lagrange_keys__())

    assert failure = Enum.find(failures, &(&1 =~ key <> ":"))
    assert failure =~ "reference `parent_id`"

    File.write!(
      path,
      String.replace(File.read!(path), key <> "\n", key <> "  # change: drop-parent\n")
    )

    assert :ok = Lock.check(path, [fx("Department")], fx("PlainSuite").__lagrange_keys__())
  end

  # guards: a reference by code is drawn as the foreign row's id, which names no row and is refused for that.
  @tag subject: "verification/FR-1588/a-reference-carries-the-destination-attribute"
  test "a reference keyed on another attribute carries the foreign row's value of it" do
    error = refused("CodeSuite", "Roster", :create, :"another_tenant_reference/shift_code")
    assert error.message =~ ":shift_code"
    assert error.message =~ "accepted the code of another tenant's"
  end

  # guards: a reference refused whatever row it names passes as a tenant refusal.
  @tag subject: "verification/FR-1588/a-reference-refused-in-its-own-tenant-proves-nothing"
  test "a reference refused for this tenant's own row fails as proving nothing" do
    name = :"another_tenant_reference/backup_code"
    error = refused("CodeSuite", "Roster", :create, name)
    assert error.message =~ ":backup_code"
    assert error.message =~ "proves nothing"

    assert :ok = Domain.run(companion("CodeKeySuite", "Roster", :create), name, %{})
  end
end
