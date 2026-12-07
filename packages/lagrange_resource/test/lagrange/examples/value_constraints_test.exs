defmodule Lagrange.Examples.ValueConstraintsTest do
  @moduledoc "`verification/FR-9115`: only a constraint that can refuse a value is a refusal candidate."
  # protects: verification/FR-9115
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.Info

  @fx "Lagrange.Examples.ValueConstraintsTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Task do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)

          attribute(:due_at, :utc_datetime_usec,
            public?: true,
            constraints: [cast_dates_as: :start_of_day, timezone: :utc]
          )

          attribute(:tags, {:array, :string}, public?: true, constraints: [nil_items?: false])
        end

        actions do
          defaults([:read])

          create :plan do
            accept([:tenant_id, :due_at, :tags])
          end
        end
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Task],
          product: Lagrange.Resource.Test.ExamplesProduct,
          derive: [:constraints],
          register: false
      end
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp entries(field) do
    key = Info.key({fx("Task"), :plan}, field)
    for {^key, reason} <- fx("Suite").__lagrange_skipped__(), do: reason
  end

  defp names do
    companion = Module.concat([fx("Suite"), "#{@fx}.Task" |> String.replace(".", ""), "Plan"])
    companion |> Info.examples() |> Enum.map(&Atom.to_string(&1.name))
  end

  @tag scenario: "verification/FR-9115/S1"
  test "a casting constraint adds no summary entry" do
    assert entries(:due_at) == []
    refute Enum.any?(names(), &String.starts_with?(&1, "due_at/"))
    assert "generated" in names()
  end

  @tag scenario: "verification/FR-9115/S2"
  test "a value constraint of an Ash type is still reported" do
    assert Enum.any?(entries(:tags), &(&1 =~ "the generator cannot invert :nil_items?")),
           inspect(entries(:tags))
  end
end
