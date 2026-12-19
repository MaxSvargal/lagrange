defmodule Lagrange.Resource.DocumentLawsTest do
  @moduledoc """
  `verification/FR-10454`: the laws of a posted document draw it with its
  lines, compare the rows of the domains it moves and read the measure
  from the data layer; an engine that posts nothing fails each law.
  """
  # protects: verification/FR-10454
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{ActionLaws, RelationLaws}
  alias Lagrange.Resource.{Invariants, Verification}

  @moduletag timeout: 300_000

  @fx "Lagrange.Resource.DocumentLawsTest.Fx"

  # Each engine writes, per line, the movements of its posting through `move.(qty)`.
  @transfer "move.(line.qty); move.(-line.qty)"
  @receipt_only "move.(line.qty)"
  @running "move.(line.qty * 1000 + length(Ash.read!(#{@fx}.Movement, authorize?: false)))"
  @nothing "_ = line"

  @guarded "changeset.data.posted"
  @unguarded "false"

  @undo_all "movements"
  @undo_but_one "Enum.drop(movements, 1)"

  defp document(name, opts) do
    post = Keyword.get(opts, :post, @transfer)
    guard = Keyword.get(opts, :guard, @guarded)
    undo = Keyword.get(opts, :undo, @undo_all)
    moves = Keyword.get(opts, :moves, ", on: [#{@fx}.Books]")

    """
    defmodule #{@fx}.#{name}Line do
      use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:qty, :integer, allow_nil?: false, public?: true, constraints: [min: 1, max: 100])
      end

      relationships do
        belongs_to(:document, #{@fx}.#{name}, allow_nil?: false, public?: true, attribute_writable?: true)
      end

      actions do
        defaults([:read, create: :*])
      end
    end

    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        extensions: [Lagrange.Resource.Invariants, Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:posted, :boolean, allow_nil?: false, public?: true, default: false)
      end

      relationships do
        has_many(:lines, #{@fx}.#{name}Line, destination_attribute: :document_id, public?: true)
        has_many(:movements, #{@fx}.Movement, destination_attribute: :document_id, public?: true)
      end

      aggregates do
        count(:moved, :movements, public?: true)
        sum(:net, :movements, :qty, public?: true, default: 0)
      end

      actions do
        defaults([:read])

        update :post do
          require_atomic?(false)
          accept([])

          change(fn changeset, _context ->
            Ash.Changeset.after_action(changeset, fn changeset, document ->
              unless #{guard} do
                move = fn qty ->
                  Ash.Seed.seed!(#{@fx}.Movement, %{
                    tenant_id: document.tenant_id,
                    document_id: document.id,
                    qty: qty
                  })
                end

                for line <- Ash.load!(document, :lines, authorize?: false).lines do
                  #{post}
                end
              end

              {:ok, document}
            end)
            |> Ash.Changeset.force_change_attribute(:posted, true)
          end)
        end

        update :unpost do
          require_atomic?(false)
          accept([])

          change(fn changeset, _context ->
            Ash.Changeset.after_action(changeset, fn _changeset, document ->
              movements = Ash.load!(document, :movements, authorize?: false).movements
              Enum.each(#{undo}, &Ash.destroy!(&1, authorize?: false))
              {:ok, document}
            end)
            |> Ash.Changeset.force_change_attribute(:posted, false)
          end)
        end
      end

      invariants do
        idempotent(:post#{moves})
        inverse(:unpost, of: :post, measure: expr(moved)#{moves})
      end

      verification do
        commutes([:post]#{moves})
        conserves(:net, over: [:post]#{moves})
      end
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Domain"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Books do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          resource(#{@fx}.Movement)
        end
      end

      defmodule #{@fx}.Movement do
        use Ash.Resource, domain: #{@fx}.Books, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:document_id, :uuid, public?: true)
          attribute(:qty, :integer, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read, :destroy, create: :*])
        end
      end

      #{document("Posting", [])}
      #{document("Silent", post: @nothing)}
      #{document("Doubling", guard: @unguarded)}
      #{document("Leaky", undo: @undo_but_one)}
      #{document("ReceiptOnly", post: @receipt_only)}
      #{document("Running", post: @running, moves: "")}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp law(name, kind) do
    resource = fx(name)
    context = %{file: __ENV__.file, line: __ENV__.line}
    product = [product: Lagrange.Resource.Test.ExamplesProduct]

    case kind do
      kind when kind in [:idempotent, :inverse] ->
        law = Enum.find(Invariants.Info.laws(resource), &(&1.kind == kind))
        ActionLaws.check(resource, law, context, product)

      kind ->
        law = Enum.find(Verification.Info.relations(resource), &(relation(&1) == kind))
        RelationLaws.check(resource, law, context, product)
    end
  end

  defp relation(%Verification.Commutes{}), do: :commutes
  defp relation(%Verification.Conserves{}), do: :conserves

  defp failure(name, kind),
    do: assert_raise(ExUnit.AssertionError, fn -> law(name, kind) end).message

  @laws [:idempotent, :inverse, :commutes, :conserves]

  @tag subject: "verification/FR-10454/a-document-drawn-with-its-lines"
  test "an engine that posts each drawn line keeps every law" do
    for kind <- @laws, do: assert(:ok = law("Posting", kind), "#{kind}")
  end

  @tag scenario: "verification/FR-10454/S1"
  test "an engine that posts nothing fails each law, naming the rows it did not move" do
    for kind <- @laws do
      message = failure("Silent", kind)
      assert message =~ "no draw moved a row of [#{@fx}.Books]", "#{kind}: #{message}"
    end
  end

  @tag scenario: "verification/FR-10454/S2"
  test "a repeated post that writes its movements again fails idempotence, naming the movement" do
    message = failure("Doubling", :idempotent)
    assert message =~ ":post twice differs from once"
    assert message =~ "#{@fx}.Movement :new"
    assert message =~ "lines: ["
  end

  @tag scenario: "verification/FR-10454/S3"
  test "an unpost that leaves a movement fails the inverse law on the loaded measure" do
    message = failure("Leaky", :inverse)
    assert message =~ ":unpost does not undo :post"
    assert message =~ ~r/the measure was 0 before :post, [1-9]\d* after :unpost/
  end

  @tag scenario: "verification/FR-10454/S4"
  test "a transfer that writes the receipt without the issue fails conservation" do
    assert failure("ReceiptOnly", :conserves) =~ "conserves :net"
  end

  @tag scenario: "verification/FR-10454/S5"
  test "commutes compares the movements of a domain the document traces to through its relationships" do
    message = failure("Running", :commutes)
    assert message =~ "does not commute"
    assert message =~ "#{@fx}.Movement"
  end
end
