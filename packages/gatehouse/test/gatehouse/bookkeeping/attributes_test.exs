defmodule Gatehouse.Bookkeeping.AttributesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping.Attributes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git!(root, args), do: {_, 0} = System.cmd("git", args, cd: root)

  test "a tracked ceiling or baseline with no driver line is a finding naming the line to add",
       %{tmp_dir: root} do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      ~s([bookkeeping: [kinds: [scalar: ["**/*.ceiling"], baseline: ["baselines/*.tsv"]]]])
    )

    File.mkdir_p!(Path.join(root, "app"))
    File.mkdir_p!(Path.join(root, "baselines"))
    File.write!(Path.join(root, "app/bytes.ceiling"), "10\n")
    File.write!(Path.join(root, "baselines/graph.tsv"), "a\t1\n")
    File.write!(Path.join(root, ".gitattributes"), "*.ceiling merge=bookkeeping\n")
    git!(root, ["init", "-b", "main", "-q"])
    git!(root, ["add", "-A"])

    assert [finding] = Attributes.findings(root)
    assert finding.file == "baselines/graph.tsv"
    assert finding.message =~ "add `baselines/*.tsv merge=bookkeeping`"

    File.write!(
      Path.join(root, ".gitattributes"),
      "*.ceiling merge=bookkeeping\n*.tsv merge=bookkeeping\n"
    )

    assert Attributes.findings(root) == []
  end
end
