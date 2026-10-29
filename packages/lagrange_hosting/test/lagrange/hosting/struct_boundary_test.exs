defmodule Lagrange.Hosting.StructBoundaryTest do
  @moduledoc """
  The two struct types stay distinct (003 T053, data-model.md, `012` research
  R3).

  ## Why two types rather than one

  The domain interface returns `Lagrange.Hosting.SandboxRecord` — the registry
  row, carrying placement, status, and timestamps. A mechanism receives
  `ExSandbox.Sandbox`, a narrower struct built at the call site.

  Collapsing them is the obvious simplification and the wrong one in both
  directions. Handing the record to a mechanism gives it `environment_id`,
  `data_store_ref`, `data_store_placement`, and `status` — host bookkeeping a
  mechanism has no business reading, and the moment one does, host placement
  decisions cannot change without breaking it. Returning the mechanism struct
  to callers loses exactly the bookkeeping they need.

  `status` matters most. A mechanism reports *actual* state through `status/1`
  rather than reading recorded state, and that is precisely what makes
  reconciliation possible. A mechanism that could read the recorded
  status would have no reason to go look, and the two could never disagree —
  so reconciliation would have nothing to reconcile.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a mechanism receives a narrower struct than the registry record

  # The host bookkeeping that must never reach a mechanism.
  @withheld [
    :environment_ref,
    :data_store_ref,
    :data_store_placement,
    :state,
    :state_changed_at,
    :inserted_at,
    :updated_at
  ]

  describe "the mechanism struct is narrower than the record" do
    @tag subject: "Lagrange.Hosting.SandboxRecord/withholds-every-host-bookkeeping-field"
    test "it withholds every host-bookkeeping field" do
      mechanism_fields = ExSandbox.Sandbox.__struct__() |> Map.from_struct() |> Map.keys()

      leaked = Enum.filter(@withheld, &(&1 in mechanism_fields))

      assert leaked == [],
             """
             `ExSandbox.Sandbox` carries host bookkeeping a mechanism must not see:

               #{inspect(leaked)}

             A mechanism that reads these has coupled itself to host placement
             decisions (012 research R3), and a mechanism that can read recorded
             `state` has no reason to report actual state -- which is what
             FR-015's reconciliation depends on.
             """
    end

    @tag subject:
           "Lagrange.Hosting.SandboxRecord/registry-record-carries-bookkeeping-mechanism-lacks"
    test "the registry record carries the bookkeeping the mechanism lacks" do
      # The other direction, so the test cannot be satisfied by both structs
      # simply being narrow.
      record_fields =
        Lagrange.Hosting.SandboxRecord
        |> Ash.Resource.Info.attributes()
        |> Enum.map(& &1.name)

      missing = Enum.reject(@withheld, &(&1 in record_fields))

      assert missing == [],
             "the registry record is missing bookkeeping callers need: #{inspect(missing)}"
    end

    @tag subject: "Lagrange.Hosting.SandboxRecord/two-carry-different-field-sets"
    test "the two carry different field sets" do
      # Not `refute ModuleA == ModuleB`: comparing two literal module atoms is
      # a tautology the compiler decides, which is why it emits a
      # "comparison between distinct types" warning. Distinct *names* were
      # never the property worth asserting anyway -- two modules could have
      # different names and identical fields, which is the collapse this whole
      # describe block exists to prevent.
      mechanism_fields = ExSandbox.Sandbox.__struct__() |> Map.from_struct() |> Map.keys()

      record_fields =
        Lagrange.Hosting.SandboxRecord |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

      refute MapSet.equal?(MapSet.new(mechanism_fields), MapSet.new(record_fields)),
             "the mechanism struct and the registry record carry identical fields; the " <>
               "narrowing 012 research R3 requires has collapsed"
    end
  end

  describe "to_sandbox/2 performs the narrowing" do
    @tag subject: "Lagrange.Hosting.SandboxRecord/returns-mechanism-struct-record"
    test "it returns the mechanism struct, not the record" do
      record = %Lagrange.Hosting.SandboxRecord{
        id: Ash.UUID.generate(),
        owner_ref: "owner-1",
        environment_ref: Ash.UUID.generate(),
        state: :provisioned,
        data_store_ref: "sandbox_abc",
        data_store_placement: "localhost:5434",
        mechanism: :beam
      }

      narrowed = Lagrange.Hosting.SandboxRecord.to_sandbox(record)

      assert narrowed.__struct__ == ExSandbox.Sandbox

      # Asserted on the produced value rather than only on the struct
      # definition: a field could be absent from the struct and still smuggled
      # through `context`, which is a map.
      flattened = inspect(narrowed, limit: :infinity)

      refute flattened =~ "data_store_placement"
      refute flattened =~ "localhost:5434"
    end
  end
end
