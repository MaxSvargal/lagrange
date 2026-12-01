defmodule Lagrange.Examples.GateProfileTest do
  @moduledoc "`verification/FR-1239`: a derived suite's cost is bounded per gate."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Gate, Matrix}

  @fx "Lagrange.Examples.GateProfileTest.Fx"
  @kinds [:clerk, :owner, :manager, :auditor, :viewer, :guest]
  @allowed [:clerk, :owner, :manager, :auditor]

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Note"])) do
      Code.compile_string("""
      defmodule #{@fx}.SixKinds do
        @behaviour Lagrange.Examples.Product
        alias Lagrange.Resource.Test.ExamplesProduct, as: P
        defdelegate tenant(opts), to: P
        defdelegate tenant_state(tenant, state), to: P
        defdelegate scope(tenant, actor), to: P

        def actor(kind, company),
          do: Ash.Seed.seed!(Lagrange.Resource.Test.ExamplesProduct.Clerk, %{company_id: company.id, role: kind})

        def actor_kinds, do: #{inspect(@kinds)}
        def tenant_states, do: [:active]
        def member, do: :clerk
      end

      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      for name <- [Note, Other] do
        defmodule Module.concat(#{@fx}, name) do
          use Ash.Resource,
            domain: #{@fx}.Domain,
            data_layer: Ash.DataLayer.Ets,
            authorizers: [Ash.Policy.Authorizer]

          ets do
            private?(true)
          end

          attributes do
            uuid_primary_key(:id)
            attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
            attribute(:title, :string, allow_nil?: false, public?: true)
          end

          actions do
            defaults([:read])

            create :create do
              accept([:tenant_id, :title])
            end
          end

          policies do
            policy action_type(:create) do
              authorize_if(actor_attribute_equals(:role, :clerk))
              authorize_if(actor_attribute_equals(:role, :owner))
              authorize_if(actor_attribute_equals(:role, :manager))
              authorize_if(actor_attribute_equals(:role, :auditor))
            end

            policy action_type(:read) do
              authorize_if(always())
            end
          end
        end
      end
      """)
    end

    %{note: Module.concat([@fx, "Note"]), other: Module.concat([@fx, "Other"])}
  end

  setup do
    test = self()
    handler = "gate-profile-#{System.unique_integer()}"

    :telemetry.attach_many(
      handler,
      [[:lagrange, :examples, :matrix, :can], [:lagrange, :examples, :matrix, :call]],
      fn [_, _, _, kind], _measure, meta, _ -> send(test, {kind, meta.cell}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
  end

  defp opts(note, gate),
    do: [
      product: Module.concat([@fx, "SixKinds"]),
      gate: gate,
      touched: :all,
      skip: [{note, :read}],
      expected: fn _resource, _action, kind, _state ->
        if kind in @allowed, do: :allow, else: :refuse
      end
    ]

  defp drain(kind, acc \\ []) do
    receive do
      {^kind, cell} -> drain(kind, [cell | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "verification/FR-1239/S1"
  test "precommit checks every cell and calls once per action and decision", %{note: note} do
    drain(:can) && drain(:call)
    assert {:ok, decisions} = Matrix.check(note, opts(note, :precommit))
    assert Enum.count(decisions, fn {_cell, decision} -> decision == :allow end) == 4

    assert length(drain(:can)) == 6
    assert [{^note, :create, :clerk, :active}, {^note, :create, :viewer, :active}] = drain(:call)
  end

  @tag scenario: "verification/FR-1239/S2"
  test "prepush calls every cell", %{note: note} do
    drain(:can) && drain(:call)
    assert {:ok, _decisions} = Matrix.check(note, opts(note, :prepush))
    assert length(drain(:can)) == 6
    assert length(drain(:call)) == 6
  end

  @tag scenario: "verification/FR-1239/S3"
  test "under precommit an untouched resource is skipped and named", %{note: note, other: other} do
    opts = Keyword.put(opts(note, :precommit), :touched, [note])
    assert {:ok, _decisions} = Matrix.check(note, opts)

    assert {:skipped, "untouched under precommit"} =
             Matrix.check(other, Keyword.put(opts, :skip, [{other, :read}]))

    assert ExUnit.CaptureIO.capture_io(fn ->
             Matrix.assert!(other, Keyword.put(opts, :skip, [{other, :read}]))
           end) =~ "#{inspect(other)}/matrix: skipped"

    assert Gate.selected?(other, gate: :prepush, touched: [note])
  end

  @tag subject: "verification/FR-1239/a-falling-profile-is-refused"
  test "a property profile whose counts fall from gate to gate is refused" do
    assert [precommit: 5, prepush: 50, nightly: 500] =
             Gate.profile!(precommit: 5, prepush: 50, nightly: 500)

    assert_raise ArgumentError, ~r/precommit <= prepush <= nightly/, fn ->
      Gate.profile!(precommit: 100, prepush: 50, nightly: 500)
    end
  end

  # guards: an edit of a resource's policy check or change module leaves it untouched under precommit.
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1239/a-policy-check-or-change-module-touches-its-resource"
  test "a policy check or a change module, wherever it sits, touches the resource",
       %{tmp_dir: tmp} do
    fx = "Lagrange.Examples.GateProfileTest.Files"

    files = %{
      "fx/own_row.ex" => """
      defmodule #{fx}.OwnRow do
        use Ash.Policy.SimpleCheck
        def describe(_opts), do: "own row"
        def match?(_actor, _context, _opts), do: true
      end
      """,
      "fx/stamp.ex" => """
      defmodule #{fx}.Stamp do
        use Ash.Resource.Change
        def change(changeset, _opts, _context), do: changeset
      end
      """,
      "far/far_stamp.ex" => """
      defmodule #{fx}.FarStamp do
        use Ash.Resource.Change
        def change(changeset, _opts, _context), do: changeset
      end
      """,
      "fx/card.ex" => """
      defmodule #{fx}.Card do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: Ash.DataLayer.Ets,
          authorizers: [Ash.Policy.Authorizer]

        attributes do
          uuid_primary_key(:id)
        end

        actions do
          defaults([:read])

          create :create do
            change(#{fx}.Stamp)
            change(#{fx}.FarStamp)
          end
        end

        policies do
          policy always() do
            authorize_if(#{fx}.OwnRow)
          end
        end
      end
      """
    }

    unless Code.ensure_loaded?(Module.concat([fx, "Card"])) do
      for name <- ["fx/own_row.ex", "fx/stamp.ex", "far/far_stamp.ex", "fx/card.ex"] do
        path = Path.join(tmp, name)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, files[name])
        Code.compile_file(path)
      end
    end

    card = Module.concat([fx, "Card"])
    selected? = &Gate.selected?(card, gate: :precommit, touched: &1)

    assert selected?.(["fx/card.ex"])
    assert selected?.(["fx/own_row.ex"])
    assert selected?.(["fx/stamp.ex"])
    assert selected?.([Module.concat([fx, "OwnRow"])])
    assert selected?.(["far/far_stamp.ex"])
    refute selected?.(["fx/other.ex"])
  end

  @deps "Lagrange.Examples.GateProfileTest.Deps"

  # Each fixture as a file under `dir`, the resource naming every kind of module it depends on.
  defp dependency_files do
    fx = @deps

    simple_check = fn name, body ->
      """
      defmodule #{fx}.#{name} do
        use Ash.Policy.SimpleCheck
        def describe(_opts), do: "#{name}"
        def match?(actor, context, opts), do: #{body}
      end
      """
    end

    %{
      "own/helper.ex" => "defmodule #{fx}.Helper do\n  def ok?, do: true\nend\n",
      # Delegates to the check the package's test config names under `operator_access`,
      # `Lagrange.Resource.Test.Fakes.OperatorCheck`.
      "own/delegate.ex" =>
        simple_check.(
          "Delegate",
          "Keyword.fetch!(Application.fetch_env!(:lagrange_resource, :operator_access), " <>
            ":operator_check).match?(actor, context, opts)"
        ),
      "own/prep.ex" => """
      defmodule #{fx}.Prep do
        use Ash.Resource.Preparation
        def prepare(query, _opts, _context), do: if(#{fx}.Helper.ok?(), do: query, else: query)
      end
      """,
      "own/calc.ex" => """
      defmodule #{fx}.Calc do
        use Ash.Resource.Calculation
        def calculate(records, _opts, _context), do: Enum.map(records, fn _ -> "x" end)
      end
      """,
      "own/manual.ex" => """
      defmodule #{fx}.Manual do
        use Ash.Resource.ManualCreate
        def create(changeset, _opts, _context), do: Ash.DataLayer.Ets.create(changeset.resource, changeset)
      end
      """,
      "shared/far_change.ex" => """
      defmodule #{fx}.FarChange do
        use Ash.Resource.Change
        def change(changeset, _opts, _context), do: changeset
      end
      """,
      "other/unrelated.ex" => "defmodule #{fx}.Unrelated do\n  def ok?, do: true\nend\n",
      "own/vanished.ex" => "defmodule #{fx}.Vanished do\n  def ok?, do: true\nend\n",
      "own/ledger.ex" => """
      defmodule #{fx}.Ledger do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: Ash.DataLayer.Ets,
          authorizers: [Ash.Policy.Authorizer]

        attributes do
          uuid_primary_key(:id)
        end

        calculations do
          calculate(:label, :string, #{fx}.Calc)
        end

        preparations do
          prepare(#{fx}.Prep)
        end

        actions do
          defaults([:read])

          create :create do
            manual(#{fx}.Manual)
            change(#{fx}.FarChange)
          end
        end

        policies do
          policy always() do
            authorize_if(#{fx}.Delegate)
          end
        end
      end
      """
    }
  end

  # guards: an edit of a module a resource reaches only through another module, its DSL beyond
  # checks and changes, config or the kit leaves it untouched under precommit; a module whose
  # object code cannot be read is skipped.
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1239/what-the-compiler-sees-a-resource-depend-on-touches-it"
  test "a module the resource reaches through code, DSL or config touches it; unknown runs",
       %{tmp_dir: tmp} do
    ledger = Module.concat(@deps, "Ledger")

    unless Code.ensure_loaded?(ledger) do
      files =
        for {name, text} <- dependency_files() do
          path = Path.join(tmp, name)
          File.mkdir_p!(Path.dirname(path))
          File.write!(path, text)
          path
        end

      ebin = Path.join(tmp, "ebin")
      File.mkdir_p!(ebin)

      {:ok, modules, _warnings} =
        Kernel.ParallelCompiler.compile_to_path(files, ebin, return_diagnostics: true)

      # Loaded from their object code, as a project's own modules are.
      Code.prepend_path(ebin)

      for module <- modules do
        :code.purge(module)
        :code.delete(module)
        {:module, ^module} = :code.load_file(module)
      end
    end

    selected? = &Gate.selected?(ledger, gate: :precommit, touched: &1)

    for name <- ~w(own/ledger.ex own/delegate.ex own/prep.ex own/helper.ex
                   own/calc.ex own/manual.ex shared/far_change.ex) do
      assert selected?.([name]), name
    end

    # The check the delegate reads from config, reached through the app env its code names.
    assert selected?.(["test/support/lagrange/resource/test/fakes.ex"])
    assert selected?.([Lagrange.Resource.Test.Fakes.OperatorCheck])

    assert selected?.(["packages/any/config/test.exs"])
    refute selected?.(["other/unrelated.ex"])

    # The kit's own sources run every suite; the gate's tooling, which no resource runs, none.
    assert selected?.([
             "packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex"
           ])

    assert selected?.([Lagrange.Examples.Derive])
    refute selected?.(["packages/gatehouse/lib/gatehouse/touched.ex"])

    # A module that is no resource, such as a form a golden file renders, follows its code too.
    prep = &Gate.selected?(Module.concat(@deps, "Prep"), gate: :precommit, touched: &1)
    assert prep.(["own/helper.ex"])
    refute prep.(["other/unrelated.ex"])

    # A module whose object code cannot be read: its dependencies are unknown, so it runs.
    vanished = Module.concat(@deps, "Vanished")
    File.rm!(:code.which(vanished))
    assert Gate.selected?(vanished, gate: :precommit, touched: ["other/unrelated.ex"])
  end
end
