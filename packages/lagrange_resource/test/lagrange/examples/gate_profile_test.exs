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
  test "a policy check or a change module beside the resource touches it", %{tmp_dir: tmp} do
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
    refute selected?.(["far/far_stamp.ex"])
    refute selected?.(["fx/other.ex"])
  end
end
