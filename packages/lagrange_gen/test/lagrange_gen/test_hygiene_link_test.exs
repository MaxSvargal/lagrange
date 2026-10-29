defmodule LagrangeGen.TestHygieneLinkTest do
  use ExUnit.Case, async: true

  @tag scenario: "testing/FR-907/S1"
  test "a link in a test is a hit naming its line and the replacement" do
    source = """
    test "links", %{tmp_dir: dir} do
      File.ln_s!(dir, Path.join(dir, "loop"))
      :ok = File.ln_s(dir, Path.join(dir, "again"))
    end
    """

    assert [%{line: 2, rule: :link, instead: instead}, %{line: 3, rule: :link}] =
             LagrangeGen.TestHygiene.findings(source, [:link])

    assert instead =~ "System.tmp_dir!/0"
  end
end
