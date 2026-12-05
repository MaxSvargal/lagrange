defmodule Lagrange.Loop.HealthPassLandedDraftTest do
  # protects: coding-loop/FR-2044 an open draft whose scenario ids the base's
  # tests already cite is one `landed-draft:REPO:CHANGE` alert of the health
  # pass, opened once, kept while it stays a draft and resolved on approval.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Inbox}

  # Built, so the cited-ids gate reads no fixture id as a citation.
  @nine "cap/FR-#{8 + 1}"
  @seven "cap/FR-#{6 + 1}"

  @spec_two """
  ### Requirement: `#{@nine}` - two scenarios

  #### Scenario: one {##{@nine}/S1}
  #### Scenario: two {##{@nine}/S2}
  """

  @spec_lone """
  ### Requirement: `#{@seven}` - one scenario

  #### Scenario: lone {##{@seven}/S1}
  """

  @cites """
  defmodule CTest do
    @tag scenario: "#{@nine}/S1"
    test "one", do: :ok
  end
  """

  setup %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" => %{spec: @spec_two, meta: "status: draft\n"},
          "d" => %{spec: @spec_lone, meta: "status: draft\n"}
        },
        files: %{"test/c_test.exs" => @cites}
      )

    {:ok, root: root, repo: HealthPass.repository(root), log: Path.join(dir, "decisions.tsv")}
  end

  defp pass(ctx), do: HealthPass.run(ctx.root, log: ctx.log, units: nil, main: ctx.root)

  defp key(ctx, change), do: "alert:landed-draft:#{ctx.repo}:#{change}"

  defp items(ctx, change), do: for(i <- Inbox.rows(ctx.repo), i.key == key(ctx, change), do: i)

  @tag scenario: "coding-loop/FR-2044/S1"
  test "a draft with cited scenarios opens one item", ctx do
    assert key(ctx, "c") in pass(ctx).opened
    refute key(ctx, "c") in pass(ctx).opened

    assert [item] = items(ctx, "c")
    assert item.reason =~ "1 of 2 scenarios cited"
    assert item.reason =~ "test/c_test.exs"
  end

  @tag scenario: "coding-loop/FR-2044/S2"
  test "a draft with no cited scenario opens nothing", ctx do
    write!(ctx.root, "test/d_test.exs", """
    defmodule DTest do
      @tag scenario: "#{@seven}/S1"
      test "lone", do: :ok
    end
    """)

    pass(ctx)
    assert items(ctx, "d") == []
    assert HealthPass.LandedDraft.findings(nil) == []
  end

  @tag scenario: "coding-loop/FR-2044/S3"
  test "approving the change resolves its item", ctx do
    assert key(ctx, "c") in pass(ctx).opened

    meta = Path.join(ctx.root, "openspec/changes/c/.openspec.yaml")
    File.write!(meta, String.replace(File.read!(meta), "status: draft", "status: approved"))
    git!(ctx.root, ["commit", "-q", "-am", "approve c"])

    assert key(ctx, "c") in pass(ctx).resolved
    assert items(ctx, "c") == []
  end
end
