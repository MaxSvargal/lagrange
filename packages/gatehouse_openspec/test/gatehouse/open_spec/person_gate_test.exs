defmodule Gatehouse.OpenSpec.PersonGateTest do
  @moduledoc "The person gate's settings and their export (`verification/FR-1139`)."
  use ExUnit.Case, async: true

  # protects: verification/FR-1139, verification/FR-1140

  alias Gatehouse.OpenSpec
  alias Gatehouse.OpenSpec.PersonGate

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "both settings are empty by default and an unknown key is refused" do
    settings = OpenSpec.validate([])
    assert settings[:person_gated] == []
    assert settings[:standing_permissions] == []
    assert_raise ArgumentError, fn -> OpenSpec.validate(person_gate: []) end
  end

  test "an entry the hook cannot match is refused" do
    good = %{id: "a", command: ["mix"], recorded: ~D[2026-11-07]}
    assert OpenSpec.validate(person_gated: [["mix"]], standing_permissions: [good])

    for bad <- ["mix lagrange.loop accept", [], [""], [:mix]] do
      assert_raise ArgumentError, ~r/person_gated/, fn ->
        OpenSpec.validate(person_gated: [bad])
      end
    end

    for bad <- [
          Map.delete(good, :recorded),
          Map.put(good, :until, 1),
          %{good | command: []},
          %{good | id: "a b"}
        ] do
      assert_raise ArgumentError, ~r/standing_permissions/, fn ->
        OpenSpec.validate(standing_permissions: [bad])
      end
    end
  end

  test "the export holds the entries and the hash of the file it read", %{tmp_dir: root} do
    source = """
    [extensions: [Gatehouse.OpenSpec], openspec: [
      person_gated: [~w(mix lagrange.loop accept)],
      standing_permissions: [%{id: "a", command: ["mix"], recorded: ~D[2026-11-07]}]
    ]]
    """

    File.write!(Path.join(root, ".gatehouse.exs"), source)

    assert root |> PersonGate.export() |> File.read!() |> JSON.decode!() == %{
             "hash" => Base.encode16(:crypto.hash(:sha256, source), case: :lower),
             "person_gated" => [["mix", "lagrange.loop", "accept"]],
             "standing_permissions" => [
               %{"id" => "a", "command" => ["mix"], "recorded" => "2026-11-07"}
             ]
           }
  end
end
