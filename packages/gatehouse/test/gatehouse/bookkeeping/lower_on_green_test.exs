# protects: testing/FR-1038/S1 S2 S3 S4 - a green run lowers its rows in a commit of their own, and nothing else does
defmodule Gatehouse.Bookkeeping.LowerOnGreenTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping.Lower
  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config """
  [
    bookkeeping: [
      kinds: [baseline: ["ops/baselines/*.tsv"]],
      ratchets: [
        {["ops/baselines/boundary_opt_outs.tsv"], owner: "@ana", debt: true},
        {["ops/baselines/*"], owner: "@ana", headroom: 0}
      ]
    ]
  ]
  """

  defp repo!(dir, files) do
    GitFixture.repo!(
      dir,
      Map.merge(
        %{
          ".gatehouse.exs" => @config,
          "ops/baselines/cited_ids.tsv" => "# Cited ids.\nagents\t704\nspecs\t3\n",
          "lib/a.ex" => "defmodule A, do: nil\n"
        },
        files
      )
    )
  end

  defp cited(measure) do
    fn root ->
      path = Path.join(root, "ops/baselines/cited_ids.tsv")
      File.write!(path, String.replace(File.read!(path), "agents\t704", "agents\t#{measure}"))
    end
  end

  defp log(dir), do: GitFixture.git!(dir, ["log", "--format=%s%n%b", "-1"])
  defp files(dir), do: GitFixture.git!(dir, ["show", "--name-only", "--format=", "HEAD"])
  defp head(dir), do: GitFixture.git!(dir, ["rev-parse", "HEAD"])

  @tag scenario: "testing/FR-1038/S1"
  test "a measure that fell is lowered in a commit holding only the row", %{tmp_dir: dir} do
    repo!(dir, %{})

    assert {:committed, rows} = Lower.run(dir, writers: [cited(703)], loop?: false)

    assert rows == ["ops/baselines/cited_ids.tsv: agents 704 -> 703"]
    assert files(dir) == "ops/baselines/cited_ids.tsv\n"
    assert log(dir) =~ "Lower ratchet rows\n"
    assert log(dir) =~ "ops/baselines/cited_ids.tsv: agents 704 -> 703"
    assert File.read!(Path.join(dir, "ops/baselines/cited_ids.tsv")) =~ "agents\t703\n"
    assert GitFixture.git!(dir, ["status", "--porcelain"]) == ""
  end

  @tag scenario: "testing/FR-1038/S2"
  test "a stale debt row is removed in a commit holding only ratchet files", %{tmp_dir: dir} do
    repo!(dir, %{
      "ops/baselines/boundary_opt_outs.tsv" =>
        "# Opt-outs.\nkit\t2  # owner: @ana until: 2027-02-03\nweb\t1  # owner: @ana until: 2027-02-03\n"
    })

    drop_web = fn root ->
      path = Path.join(root, "ops/baselines/boundary_opt_outs.tsv")
      File.write!(path, String.replace(File.read!(path), ~r/web\t1 .*\n/, ""))
    end

    assert {:committed, rows} = Lower.run(dir, writers: [drop_web], loop?: false)
    assert rows == ["ops/baselines/boundary_opt_outs.tsv: web removed"]
    assert files(dir) == "ops/baselines/boundary_opt_outs.tsv\n"
  end

  @tag scenario: "testing/FR-1038/S3"
  test "a red run changes no ratchet file", %{tmp_dir: dir} do
    repo!(dir, %{})
    before = head(dir)

    assert {:skipped, reason} =
             Lower.run(dir, writers: [cited(703)], verdict: :failed, loop?: false)

    assert reason =~ "not green"
    assert head(dir) == before
    assert GitFixture.git!(dir, ["status", "--porcelain"]) == ""
  end

  @tag scenario: "testing/FR-1038/S4"
  test "a loop session changes no ratchet file and makes no commit", %{tmp_dir: dir} do
    repo!(dir, %{})
    before = head(dir)

    assert {:skipped, reason} = Lower.run(dir, writers: [cited(703)], loop?: true)
    assert reason =~ "GATEHOUSE_LOOP"
    assert head(dir) == before
    assert GitFixture.git!(dir, ["status", "--porcelain"]) == ""
  end

  test "a tree holding another change is left alone", %{tmp_dir: dir} do
    repo!(dir, %{})
    GitFixture.put!(dir, "lib/a.ex", "defmodule A, do: :changed\n")
    before = head(dir)

    assert {:skipped, reason} = Lower.run(dir, writers: [cited(703)], loop?: false)
    assert reason =~ "lib/a.ex"
    assert head(dir) == before
    assert File.read!(Path.join(dir, "ops/baselines/cited_ids.tsv")) =~ "agents\t704\n"
  end

  test "a writer that raises a row or touches another file has that change undone",
       %{tmp_dir: dir} do
    repo!(dir, %{})

    stray = fn root ->
      File.write!(Path.join(root, "lib/a.ex"), "defmodule A, do: :stray\n")
      path = Path.join(root, "ops/baselines/cited_ids.tsv")
      File.write!(path, String.replace(File.read!(path), "specs\t3", "specs\t9"))
    end

    assert Lower.run(dir, writers: [stray], loop?: false) == :unchanged
    assert GitFixture.git!(dir, ["status", "--porcelain"]) == ""
  end
end
