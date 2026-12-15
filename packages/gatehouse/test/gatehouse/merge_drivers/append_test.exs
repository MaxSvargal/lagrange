# protects: Gatehouse.MergeDrivers.Append, the union a landing takes of append-only conflicts in a
# list (the comma the earlier last item needs) and a gettext catalog, and its refusal of any other
# conflict. Example rung: each case is a real `git merge` in a fixture repository.
defmodule Gatehouse.MergeDrivers.AppendTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture
  alias Gatehouse.MergeDrivers.Append

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config """
  config :resher,
    ash_domains: [
      Resher.Accounts,
      Resher.Catalog
    ]
  """

  @tag scenario: "landing/FR-005/S1"
  test "two items appended after the same last item land both, each with its comma", %{
    tmp_dir: dir
  } do
    conflict!(
      dir,
      "config/config.exs",
      @config,
      &add_domain(&1, "Resher.Sales"),
      &add_domain(&1, "Resher.Stock")
    )

    assert {:ok, ["config/config.exs"]} = Append.resolve(dir)

    assert File.read!(Path.join(dir, "config/config.exs")) == """
           config :resher,
             ash_domains: [
               Resher.Accounts,
               Resher.Catalog,
               Resher.Sales,
               Resher.Stock
             ]
           """

    assert GitFixture.git!(dir, ["status", "--porcelain"]) == ""
    assert GitFixture.git!(dir, ["rev-list", "--count", "--merges", "HEAD"]) == "1\n"
  end

  @tag scenario: "landing/FR-006/S1"
  test "entries both sides added to a gettext catalog land both", %{tmp_dir: dir} do
    po = ~s(msgid ""\nmsgstr ""\n\nmsgid "Save"\nmsgstr "Save"\n)

    conflict!(
      dir,
      "priv/gettext/default.pot",
      po,
      &(&1 <> ~s(\nmsgid "Sell"\nmsgstr ""\n)),
      &(&1 <> ~s(\nmsgid "Stock"\nmsgstr ""\n))
    )

    assert {:ok, ["priv/gettext/default.pot"]} = Append.resolve(dir)
    text = File.read!(Path.join(dir, "priv/gettext/default.pot"))
    assert text =~ ~s(msgid "Sell") and text =~ ~s(msgid "Stock") and text =~ ~s(msgid "Save")
  end

  @tag scenario: "landing/FR-005/S2"
  test "a conflict that changes a line refuses, naming its files, and changes nothing", %{
    tmp_dir: dir
  } do
    conflict!(
      dir,
      "config/config.exs",
      @config,
      &String.replace(&1, "Resher.Catalog", "Resher.Goods"),
      &add_domain(&1, "Resher.Stock")
    )

    before = File.read!(Path.join(dir, "config/config.exs"))

    assert Append.resolve(dir) == {:conflict, ["config/config.exs"]}
    assert File.read!(Path.join(dir, "config/config.exs")) == before

    assert GitFixture.git!(dir, ["diff", "--name-only", "--diff-filter=U"]) ==
             "config/config.exs\n"
  end

  # Main (ours) and the branch (theirs) each change `path` from `base`; `dir` stops in the merge.
  defp conflict!(dir, path, base, ours, theirs) do
    GitFixture.repo!(dir, %{path => base})
    GitFixture.git!(dir, ["config", "user.name", "t"])
    GitFixture.git!(dir, ["config", "user.email", "t@t"])
    GitFixture.git!(dir, ["checkout", "-q", "-b", "lane"])
    GitFixture.put!(dir, path, theirs.(base))
    GitFixture.commit!(dir, "theirs")
    GitFixture.git!(dir, ["checkout", "-q", "main"])
    GitFixture.put!(dir, path, ours.(base))
    GitFixture.commit!(dir, "ours")

    {_out, status} =
      System.cmd("git", ["-C", dir, "merge", "-q", "--no-edit", "lane"], stderr_to_stdout: true)

    assert status != 0
  end

  defp add_domain(text, domain),
    do: String.replace(text, "    Resher.Catalog\n", "    Resher.Catalog,\n    #{domain}\n")
end
