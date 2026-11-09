defmodule Gatehouse.OpenSpec.SpecBytesTest do
  # protects: every living spec measured against one cap (verification/FR-071), and the legacy per-spec rows read as a `warned` step (testing/FR-932)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.SpecBytes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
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
  test "a spec over the cap is reported naming the file, its size and the cap, and passes",
       %{tmp_dir: root} do
    config(root, spec_cap: 160_000)
    File.rm!(Path.join(root, @ceiling))
    put(root, @billing, String.duplicate("b", 160_200))

    refute Gatehouse.Check.blocking?(SpecBytes)

    assert messages(SpecBytes.findings(root)) == [
             "#{@billing}: spec bytes: 160200 bytes, over the spec cap of 160000"
           ]

    capture_io(fn -> assert {:warned, _text} = Gatehouse.Gates.check!(SpecBytes, root) end)
  end

  @tag scenario: "verification/FR-071/S2"
  test "a new capability under the cap passes with no row asked for", %{tmp_dir: root} do
    config(root, spec_cap: 160_000)
    File.rm!(Path.join(root, @ceiling))
    put(root, "openspec/specs/webhooks/spec.md", String.duplicate("w", 4000))

    assert SpecBytes.findings(root) == []
  end

  @tag scenario: "verification/FR-071/S3"
  test "--write under a cap writes no row and names the row file as no longer read",
       %{tmp_dir: root} do
    config(root, spec_cap: 160_000, bytes: @ceiling)
    put(root, @ceiling, "# rows\n#{@billing} 9000\n#{@routing} 5000\n")
    put(root, @billing, String.duplicate("b", 12_000))
    SpecBytes.write(root)
    SpecBytes.reset(root)

    assert File.read!(Path.join(root, @ceiling)) == "# rows\n#{@billing} 9000\n#{@routing} 5000\n"

    assert messages(SpecBytes.findings(root)) == [
             "#{@ceiling}: spec bytes: is no longer read: the spec cap of 160000 holds every spec; delete the file"
           ]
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

  @tag scenario: "testing/FR-932/S1"
  test "a spec over its row ends the step warned, naming the spec and its overage",
       %{tmp_dir: root} do
    put(root, @billing, String.duplicate("b", 130))

    capture_io(fn ->
      assert {:warned, text} = Gatehouse.Gates.check!(SpecBytes, root)
      assert text =~ "#{@billing}: spec bytes: 130 bytes, over its row of 100"
    end)
  end

  @tag scenario: "testing/FR-932/S2"
  test "a living spec with no row ends the step warned, naming the spec", %{tmp_dir: root} do
    put(root, "openspec/specs/webhooks/spec.md", "w")

    capture_io(fn ->
      assert {:warned, text} = Gatehouse.Gates.check!(SpecBytes, root)
      assert text =~ "openspec/specs/webhooks/spec.md: spec bytes: 1 bytes and no row"
    end)
  end

  @tag subject: "testing/FR-932/S2/reset-adds-and-rounds-every-row"
  test "--reset sets every living spec's row to its size rounded up", %{tmp_dir: root} do
    put(root, @billing, String.duplicate("b", 1001))
    put(root, "openspec/specs/webhooks/spec.md", "w")
    SpecBytes.reset(root)

    assert File.read!(Path.join(root, @ceiling)) ==
             "# rows\n#{@billing} 2000\n#{@routing} 1000\nopenspec/specs/webhooks/spec.md 1000\n"

    assert SpecBytes.findings(root) == []
  end
end
