defmodule Lagrange.Examples.MatrixTest do
  @moduledoc "`verification/FR-1234`: every action against every actor kind and tenant state, pinned."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.Matrix
  alias Lagrange.Resource.Test.ExamplesProduct

  @fx "Lagrange.Examples.MatrixTest.Fx"

  defp note(name, update: update, create: create, change: change) do
    """
    defmodule #{@fx}.#{name} do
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

        update :update do
          require_atomic?(false)
          accept([:title])
          #{change}
        end
      end

      policies do
        policy action_type(:create) do
          #{create}
        end

        policy action_type(:update) do
          #{update}
        end

        policy action_type(:read) do
          authorize_if(expr(tenant_id == ^actor(:company_id)))
        end
      end
    end
    """
  end

  # A note with no read action: the matrix cannot read its rows.
  defp blind_note do
    """
    defmodule #{@fx}.BlindNote do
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
        create :create do
          accept([:tenant_id, :title])
        end
      end

      policies do
        policy always() do
          forbid_if(always())
        end
      end
    end
    """
  end

  @strict "authorize_if(#{@fx}.WritesOwn)"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Domain"])) do
      Code.compile_string("""
      defmodule #{@fx}.WritesOwn do
        use Ash.Policy.SimpleCheck
        def describe(_opts), do: "a clerk or owner of the row's active company"

        def match?(%{role: role, company_state: :active, company_id: company}, context, _opts)
            when role in [:clerk, :owner] do
          case context do
            %{changeset: %{data: %{tenant_id: tenant}}} when is_binary(tenant) -> tenant == company
            %{changeset: changeset} -> Ash.Changeset.get_attribute(changeset, :tenant_id) == company
          end
        end

        def match?(_actor, _context, _opts), do: false
      end

      defmodule #{@fx}.AnyCompany do
        use Ash.Policy.SimpleCheck
        def describe(_opts), do: "a clerk or owner, whatever the company's state"

        def match?(%{role: role, company_id: company}, %{changeset: changeset}, _opts)
            when role in [:clerk, :owner],
            do: Ash.Changeset.get_attribute(changeset, :tenant_id) == company

        def match?(_actor, _context, _opts), do: false
      end

      defmodule #{@fx}.Broken do
        use Ash.Resource.Change

        def change(changeset, _opts, _context),
          do: Ash.Changeset.add_error(changeset, field: :title, message: "always refused")
      end

      defmodule #{@fx}.RefuseClerks do
        use Ash.Resource.Change

        def change(changeset, _opts, %{actor: %{role: :clerk}}) do
          Ash.Changeset.before_action(changeset, fn changeset ->
            Ash.Changeset.add_error(changeset, Ash.Error.Forbidden.exception([]))
          end)
        end

        def change(changeset, _opts, _context), do: changeset
      end

      #{note("Note", update: @strict, create: @strict, change: "")}
      #{note("LooseNote", update: "authorize_if(always())", create: @strict, change: "")}
      #{note("OpenNote", update: @strict, create: "authorize_if(#{@fx}.AnyCompany)", change: "")}
      #{note("GuardedNote", update: @strict, create: @strict, change: "change(#{@fx}.RefuseClerks)")}
      #{note("BrokenNote", update: @strict, create: @strict, change: "change(#{@fx}.Broken)")}
      #{blind_note()}

      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.OwnerUpdates do
        use Lagrange.Examples,
          for: {#{@fx}.Note, :update},
          product: Lagrange.Resource.Test.ExamplesProduct,
          register: false

        example :owner_updates do
          actor(:owner)
          given(row: {#{@fx}.Note, %{title: "draft"}})
          on(:row)
          input(title: "final")
        end
      end
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  # The decision each fixture's strict policies make.
  defp rule(_resource, :read, _kind, _state), do: :allow
  defp rule(_resource, _action, kind, :active) when kind in [:clerk, :owner], do: :allow
  defp rule(_resource, _action, _kind, _state), do: :refuse

  defp file(resource, tmp, overrides \\ %{}) do
    path = Path.join(tmp, "access.matrix")

    rows =
      for action <- [:create, :read, :update],
          kind <- ExamplesProduct.actor_kinds(),
          state <- ExamplesProduct.tenant_states() do
        cell = {resource, action, kind, state}
        "#{Matrix.key(cell)}\t#{Map.get(overrides, cell, rule(resource, action, kind, state))}\n"
      end

    File.write!(path, Enum.join(rows))
    path
  end

  defp opts(extra),
    do: Keyword.merge([product: ExamplesProduct, gate: :prepush], extra)

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1234/S1"
  test "a loosened policy fails against the pinned row", %{tmp_dir: tmp} do
    loose = fx("LooseNote")
    assert {:ok, _decisions} = Matrix.check(fx("Note"), opts(file: file(fx("Note"), tmp)))

    assert {:error, failures} = Matrix.check(loose, opts(file: file(loose, tmp)))
    assert failure = Enum.find(failures, &(&1 =~ ".update as :viewer in :active"))
    assert failure =~ "row `#{inspect(loose)}.update viewer active refuse`"
    assert failure =~ Path.join(tmp, "access.matrix")
    assert failure =~ "decides allow"
  end

  # guards: a cell the pinned file holds no row for is never compared, so a policy change passes.
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1234/a-cell-with-no-pinned-row-fails"
  test "a cell with no pinned row fails, as does one the expected function leaves out",
       %{tmp_dir: tmp} do
    note = fx("Note")
    path = file(note, tmp)
    cell = {note, :update, :viewer, :active}
    File.write!(path, String.replace(File.read!(path), Matrix.key(cell) <> "\trefuse\n", ""))

    assert {:error, [failure]} = Matrix.check(note, opts(file: path))
    assert failure =~ "#{inspect(note)}.update as :viewer in :active"
    assert failure =~ "no row in #{path}; the run decides refuse"

    expected = fn resource, action, kind, state ->
      if {resource, action, kind, state} != cell, do: rule(resource, action, kind, state)
    end

    assert {:error, [failure]} = Matrix.check(note, opts(expected: expected))
    assert failure =~ "no row in expected:"
  end

  @tag scenario: "verification/FR-1234/S2"
  test "a check and a call that disagree fail" do
    guarded = fx("GuardedNote")

    assert {:error, failures} =
             Matrix.check(guarded, opts(expected: &rule/4))

    assert [failure] = Enum.filter(failures, &(&1 =~ ".update as :clerk in :active"))
    assert failure =~ "Ash.can? true"
    assert failure =~ ":forbidden"
    refute Enum.any?(failures, &(&1 =~ ":owner"))
  end

  # guards: an allowed cell whose call fails with an error that is no refusal passes.
  @tag subject: "verification/FR-1234/an-allowed-cell-whose-call-errors-fails"
  test "an allowed cell whose call errors fails" do
    assert {:error, failures} = Matrix.check(fx("BrokenNote"), opts(expected: &rule/4))

    assert failure = Enum.find(failures, &(&1 =~ ".update as :clerk in :active"))
    assert failure =~ "Ash.can? true"
    assert failure =~ "{:invalid, :title}"
  end

  # guards: a refused cell whose rows cannot be read counts as unchanged.
  @tag subject: "verification/FR-1234/a-refused-cell-with-unreadable-rows-fails"
  test "a refused cell whose rows cannot be read fails" do
    assert {:error, failures} =
             Matrix.check(fx("BlindNote"), opts(expected: fn _, _, _, _ -> :refuse end))

    assert failure = Enum.find(failures, &(&1 =~ ".create as :clerk in :active"))
    assert failure =~ "could not read"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1234/S3"
  test "a suspended company's create, once its check is removed, fails against its row",
       %{tmp_dir: tmp} do
    open = fx("OpenNote")
    assert {:error, failures} = Matrix.check(open, opts(file: file(open, tmp)))

    suspended = Enum.filter(failures, &(&1 =~ ".create as" and &1 =~ "in :suspended"))
    assert length(suspended) == 2
    assert Enum.all?(suspended, &(&1 =~ "refuse`" and &1 =~ "decides allow"))
    assert length(failures) == 2
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1234/S4"
  test "a loosening without a change tail is not written", %{tmp_dir: tmp} do
    loose = fx("LooseNote")
    path = file(loose, tmp)
    before = File.read!(path)
    cell = {loose, :update, :viewer, :active}
    decisions = %{cell => :allow}

    assert [failure] = Matrix.write(path, loose, decisions, change: nil)
    assert failure =~ "#{inspect(loose)}.update viewer active"
    assert failure =~ "--change"
    assert File.read!(path) =~ "#{Matrix.key(cell)}\trefuse\n"

    assert [] = Matrix.write(path, loose, decisions, change: "loosen-notes")
    assert File.read!(path) =~ "#{Matrix.key(cell)}\tallow  # change: loosen-notes\n"
    refute File.read!(path) == before
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1234/S5"
  test "a written example replaces one cell, the others stay derived", %{tmp_dir: tmp} do
    note = fx("Note")
    cell = {note, :update, :owner, :suspended}
    path = file(note, tmp, %{cell => :allow})
    test = self()
    handler = "matrix-s5-#{System.unique_integer()}"

    :telemetry.attach(
      handler,
      [:lagrange, :examples, :matrix, :can],
      fn _event, _m, meta, _ ->
        send(test, {:can, meta.cell})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    assert {:ok, decisions} =
             Matrix.check(
               note,
               opts(file: path, written: [{cell, {fx("OwnerUpdates"), :owner_updates}}])
             )

    assert decisions[cell] == :allow
    assert decisions[{note, :update, :owner, :active}] == :allow
    assert decisions[{note, :update, :viewer, :suspended}] == :refuse
    refute_received {:can, ^cell}
    assert_received {:can, {_, :update, :owner, :active}}
  end
end
