defmodule Gatehouse.OpenSpec.AshSyncTableTest.Line do
  @moduledoc false
  use Ash.Resource, data_layer: :embedded

  attributes do
    attribute(:sku, :string, public?: true)
  end
end

defmodule Gatehouse.OpenSpec.AshSyncTableTest.Order do
  @moduledoc false
  use Ash.Resource,
    domain: Gatehouse.OpenSpec.AshSyncTableTest.Shop,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshStateMachine]

  state_machine do
    initial_states([:draft])
    default_initial_state(:draft)

    transitions do
      transition(:close, from: :draft, to: :closed)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:separator, :string, default: "a|b\\|c`d")
    attribute(:code, :string, constraints: [match: ~r/a\|b|c/])
    attribute(:lines, {:array, Gatehouse.OpenSpec.AshSyncTableTest.Line})
  end

  relationships do
    belongs_to(:parent, __MODULE__)
  end

  actions do
    defaults([:read])
    update(:close)

    create :import do
      manual(fn _changeset, _context -> {:error, "closed"} end)
      change(fn changeset, _context -> changeset end)
    end
  end

  policies do
    policy always() do
      description("staff | owners\nread")
      authorize_if(always())
    end

    policy always() do
      authorize_if(always())
    end
  end
end

defmodule Gatehouse.OpenSpec.AshSyncTableTest.Shop do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshSyncTableTest.Order)
  end
end

defmodule Gatehouse.OpenSpec.AshSyncTableTest do
  # protects: a derived region carries its checksum, parses back to the facts it was rendered from, and a hand edit is told from a stale region (verification/FR-1222)
  use ExUnit.Case, async: false
  # Sync: node_global -- the report writes to the node's standard error.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.AshSync
  alias Gatehouse.OpenSpec.AshSyncTableTest.Shop
  alias Gatehouse.OpenSpec.AshVerify

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @contract "openspec/specs/shop/contract.md"
  @order "resource:Gatehouse.OpenSpec.AshSyncTableTest.Order"

  setup %{tmp_dir: root} do
    put(
      root,
      @contract,
      "# Shop\n\n<!-- ash-derived:start -->\n<!-- ash-derived:end -->\n\nNotes.\n"
    )

    assert {[{:written, "shop"}], _} = AshSync.run(root, [Shop])
    %{text: File.read!(Path.join(root, @contract))}
  end

  defp check(root) do
    result = AshSync.run(root, [Shop], check: true)

    printed =
      capture_io(:stderr, fn ->
        capture_io(fn ->
          assert_raise Mix.Error, ~r{specs/shop/contract\.md}, fn ->
            AshSync.report(result, true)
          end
        end)
      end)

    {hd(elem(result, 0)), printed}
  end

  @tag scenario: "verification/FR-1222/S1"
  test "a region parses back to the facts of its domain", %{text: text} do
    facts = AshVerify.state(domains: [Shop])

    assert AshSync.parse(text) == facts
    assert facts[@order <> "/attribute:separator"]["default"] =~ "|"

    for id <- ~w(/state_machine /relationship:parent /policy:2 /transition:close:draft),
        do: assert(Map.has_key?(facts, @order <> id))

    assert Map.has_key?(facts, "resource:Gatehouse.OpenSpec.AshSyncTableTest.Line/attribute:sku")
  end

  test "each fact is one row, sorted by id, its properties sorted", %{text: text} do
    ids = for [_, id] <- Regex.scan(~r/^\| `(#{Regex.escape(@order)}[^`]*)` \| \{/m, text), do: id
    assert ids == Enum.sort(ids)

    assert text =~
             ~s(| `#{@order}/relationship:parent` | {"destination":"Gatehouse.OpenSpec.AshSyncTableTest.Order",) <>
               ~s("destination_attribute":"id","source_attribute":"parent_id","type":"belongs_to"} |\n)

    assert text =~ ~s(| `#{@order}/policy:2` | {"description":null} |\n)
  end

  test "the region opens with the checksum of the text after it", %{text: text} do
    [_, stated, rest] =
      Regex.run(
        ~r/ash-derived:start -->\n[^\n]*sha256:([0-9a-f]{64})[^\n]*\n(.*)<!-- ash-derived:end/s,
        text
      )

    assert stated == :sha256 |> :crypto.hash(rest) |> Base.encode16(case: :lower)
  end

  @tag scenario: "verification/FR-1222/S2"
  test "a row changed by hand is edited, not stale", %{tmp_dir: root, text: text} do
    put(
      root,
      @contract,
      String.replace(text, ~s("source_attribute":"parent_id"), ~s("source_attribute":"id"))
    )

    assert {{:edited, "shop", [@contract]}, printed} = check(root)
    assert printed =~ "EDITED"
    refute printed =~ "STALE"
  end

  test "a region that keeps its checksum and not the DSL is stale, prose outside is neither",
       %{tmp_dir: root, text: text} do
    put(root, @contract, String.replace(text, "Notes.", "Other notes."))
    assert {[{:current, "shop"}], _} = AshSync.run(root, [Shop], check: true)

    old = "\nan older render\n"
    sum = :sha256 |> :crypto.hash(old) |> Base.encode16(case: :lower)

    put(
      root,
      @contract,
      "<!-- ash-derived:start -->\n<!-- sha256:#{sum} -->\n#{old}<!-- ash-derived:end -->\n"
    )

    assert {{:stale, "shop", [@contract]}, printed} = check(root)
    assert printed =~ "STALE"
  end

  @tag scenario: "verification/FR-1222/S3"
  test "the escape hatches of a resource are a table", %{text: text} do
    assert text =~ "#### Escape hatches"
    assert text =~ "| `#{@order}/action:import` | change, manual |\n"
  end
end
