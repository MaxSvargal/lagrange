defmodule Gatehouse.OpenSpec.SpecBytesTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.SpecBytes

  @moduletag :tmp_dir
  @billing "openspec/specs/billing/spec.md"
  @routing "openspec/specs/routing/spec.md"
  @ceiling "openspec/specs/bytes.ceiling"

  setup %{tmp_dir: root} do
    config(root, bytes: @ceiling)
    put(root, @billing, String.duplicate("b", 100))
    put(root, @routing, String.duplicate("r", 50))
    put(root, @ceiling, "# rows\n#{@billing} 100\n#{@routing} 50\n")
    :ok
  end

  @tag scenario: "verification/FR-071/S1"
  test "a spec over its ceiling is reported naming the file, its size and its ceiling",
       %{tmp_dir: root} do
    refute Gatehouse.Check.blocking?(SpecBytes)
    assert SpecBytes.findings(root) == []
    put(root, @billing, String.duplicate("b", 120))

    assert messages(SpecBytes.findings(root)) == [
             "#{@billing}: spec bytes: 120 bytes, over its row of 100 in #{@ceiling}"
           ]
  end

  @tag scenario: "verification/FR-071/S2"
  test "a new capability with no row is reported naming the file", %{tmp_dir: root} do
    put(root, "openspec/specs/webhooks/spec.md", "w")

    assert messages(SpecBytes.findings(root)) == [
             "openspec/specs/webhooks/spec.md: spec bytes: 1 bytes and no row in #{@ceiling}"
           ]
  end

  @tag scenario: "verification/FR-071/S3"
  test "--write lowers the shrunk spec's row and leaves the grown one's", %{tmp_dir: root} do
    put(root, @billing, String.duplicate("b", 60))
    put(root, @routing, String.duplicate("r", 70))
    SpecBytes.write(root)

    assert File.read!(Path.join(root, @ceiling)) == "# rows\n#{@billing} 60\n#{@routing} 50\n"
  end

  @tag subject: "testing/FR-303/S3/a-ceiling-for-a-missing-path-fails"
  test "a row for a spec that is gone is a blocking finding", %{tmp_dir: root} do
    File.rm!(Path.join(root, @routing))

    assert [%{blocking: true, file: @ceiling, message: message}] = SpecBytes.findings(root)
    assert message =~ "#{@routing} is no living spec"
  end

  test "with no bytes setting the check finds nothing", %{tmp_dir: root} do
    config(root, [])
    put(root, @billing, String.duplicate("b", 500))
    assert SpecBytes.findings(root) == []
  end
end
