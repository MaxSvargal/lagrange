defmodule Gatehouse.OpenSpec.ApproveAmendmentTest do
  # protects: an amendment of an approved contract only widens it (verification/FR-1212)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve
  alias Gatehouse.OpenSpec.ContractComparator.Lines

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Reformatted do
    @moduledoc false
    @behaviour Gatehouse.OpenSpec.ContractComparator

    @impl true
    def section(key, approved, proposed), do: Lines.section(key, approved, proposed)

    @impl true
    def test_file(path, approved, proposed) do
      if squash(approved) == squash(proposed),
        do: :additive,
        else: Lines.test_file(path, approved, proposed)
    end

    defp squash(text), do: String.replace(text, ~r/\s+/, "")
  end

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  @delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1008` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1008/S1}
  - **WHEN** asked
  - **THEN** it does

  #### Scenario: it does again {#verification/FR-1008/S2}
  - **WHEN** asked again
  - **THEN** it does again
  """

  @dirs [proposed_contract: "proposed/contract.yaml", proposed_contract_dir: "proposed/contract"]
  @statuses ~w(draft approved in-progress implemented verified archived)

  @s1 "  - id: verification/FR-1008/S1\n    test: contract/order_test.exs\n    app: demo\n"
  @s2 "  - id: verification/FR-1008/S2\n    test: contract/order_test.exs\n    app: demo\n"
  @approved "version: 1\nnon_goals:\n  - a\n  - b\nscenarios:\n" <> @s1
  @order_test "defmodule OrderTest do\n  test \"a\" do\n    assert 1\n  end\nend\n"
  @order_appended "defmodule OrderTest do\n  test \"a\" do\n    assert 1\n  end\n\n  test \"b\" do\n    assert 2\n  end\nend\n"

  defp fixture(root, status, proposed, settings \\ []) do
    config(root, @dirs ++ [statuses: @statuses] ++ settings)

    files =
      Map.merge(
        %{
          ".openspec.yaml" => "status: #{status}\n",
          "proposal.md" => @proposal,
          "specs/verification/spec.md" => @delta,
          "contract.yaml" => @approved,
          "contract/order_test.exs" => @order_test
        },
        Map.new(proposed, fn {path, body} -> {"proposed/" <> path, body} end)
      )

    change(root, "a", files)
    git_init(root)
    commit(root, "fixture")
    git_out(root, ~w(rev-parse HEAD))
  end

  defp git_out(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  defp read(root, rel), do: File.read!(Path.join([root, "openspec/changes/a", rel]))
  defp status(root), do: read(root, ".openspec.yaml")

  defp reapprove(root, opts \\ []),
    do:
      Approve.approve(
        root,
        ~w(a),
        Keyword.merge([actor: :person, reapprove: true, commit: true], opts)
      )

  defp approve_task(root, argv, actor \\ "") do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.approve", #{inspect(argv)})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: [{"GATEHOUSE_ACTOR", actor}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
      stderr_to_stdout: true
    )
  end

  @tag scenario: "verification/FR-1212/S1"
  test "a widening amendment replaces the contract and its tests and names itself", %{
    tmp_dir: root
  } do
    widened = @approved <> @s2

    fixture(root, "in-progress", %{
      "contract.yaml" => widened,
      "contract/order_test.exs" => @order_appended
    })

    assert {:ok, %{approved: ["a"], refused: [], commit: sha}} = reapprove(root)
    assert is_binary(sha)
    assert read(root, "contract.yaml") == widened
    assert read(root, "contract/order_test.exs") == @order_appended
    refute File.exists?(Path.join(root, "openspec/changes/a/proposed"))
    assert status(root) == "status: in-progress\n"

    message = git_out(root, ~w(log -1 --format=%B))
    assert message =~ "Approved-By: person\n"
    assert message =~ "Approval-Kind: amendment\n"
    assert message =~ "Amends: a"
    assert git_out(root, ~w(status --porcelain)) == ""
  end

  @tag scenario: "verification/FR-1212/S2"
  test "an approved scenario that changes its test is refused", %{tmp_dir: root} do
    moved = String.replace(@approved, "contract/order_test.exs", "contract/other_test.exs")
    head = fixture(root, "in-progress", %{"contract.yaml" => moved})

    assert {output, status} = approve_task(root, ["a", "--reapprove", "--commit"])
    assert status != 0
    assert output =~ "verification/FR-1008/S1"
    assert output =~ "contract/order_test.exs"
    assert output =~ "contract/other_test.exs"
    assert output =~ ~r/^fix: .*--narrow/m
    assert read(root, "contract.yaml") == @approved
    assert git_out(root, ~w(rev-parse HEAD)) == head

    assert {:ok, %{approved: [], fixes: ["approve.narrows"]}} = reapprove(root)
    assert read(root, "contract.yaml") == @approved
  end

  @tag scenario: "verification/FR-1212/S3"
  test "a rewritten section or test file is refused and nothing is written", %{tmp_dir: root} do
    narrowed = String.replace(@approved, "  - b\n", "")
    lost = String.replace(@order_test, "    assert 1\n", "")

    head =
      fixture(root, "in-progress", %{
        "contract.yaml" => narrowed,
        "contract/order_test.exs" => lost
      })

    assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.narrows"]}} =
             reapprove(root)

    assert reason =~ "non_goals"
    assert reason =~ "contract/order_test.exs"
    assert read(root, "contract.yaml") == @approved
    assert read(root, "contract/order_test.exs") == @order_test
    assert read(root, "proposed/contract.yaml") == narrowed
    assert git_out(root, ~w(rev-parse HEAD)) == head
    assert git_out(root, ~w(status --porcelain)) == ""
  end

  @tag scenario: "verification/FR-1212/S4"
  test "a product's comparator judges a reformatted test file additive", %{tmp_dir: root} do
    reflowed = "defmodule OrderTest do\n  test \"a\" do assert 1 end\nend\n"
    proposed = %{"contract.yaml" => @approved, "contract/order_test.exs" => reflowed}

    fixture(root, "in-progress", proposed, contract_comparator: Reformatted)
    assert {:ok, %{approved: ["a"], refused: []}} = reapprove(root)
    assert read(root, "contract/order_test.exs") == reflowed

    File.rm_rf!(root)
    File.mkdir_p!(root)
    fixture(root, "in-progress", proposed)

    assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.narrows"]}} =
             reapprove(root)

    assert reason =~ "contract/order_test.exs"
  end

  @tag scenario: "verification/FR-1212/S5"
  test "an implemented change is amended under reapprove_statuses, and refused without it", %{
    tmp_dir: root
  } do
    widened = %{"contract.yaml" => @approved <> @s2}
    head = fixture(root, "implemented", widened)

    assert {:ok, %{approved: [], fixes: ["approve.not_draft"]}} = reapprove(root)
    assert read(root, "contract.yaml") == @approved
    assert git_out(root, ~w(rev-parse HEAD)) == head

    config(root, @dirs ++ [statuses: @statuses, reapprove_statuses: ~w(in-progress implemented)])
    commit(root, "allow implemented")

    assert {:ok, %{approved: ["a"], refused: []}} = reapprove(root)
    assert read(root, "contract.yaml") == @approved <> @s2
    assert status(root) == "status: implemented\n"
  end

  test "an approved change approved again without --reapprove meets the same rule", %{
    tmp_dir: root
  } do
    fixture(root, "approved", %{"contract.yaml" => String.replace(@approved, @s1, "")})

    assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.narrows"]}} =
             Approve.approve(root, ~w(a), actor: :person)

    assert reason =~ "drops the scenario verification/FR-1008/S1"
  end

  describe "a narrowing by a person" do
    @head "version: 1\nnon_goals:\n  - a\n  - b\nscenarios:\n"
    @stock "  - id: verification/FR-1008/S2\n    test: contract/stock_test.exs\n    app: demo\n"
    @stock_test "defmodule StockTest do\n  test \"b\" do\n    assert 2\n  end\nend\n"
    @covers "Covers: contract.yaml#verification/FR-1008/S2\nCovers: contract/stock_test.exs\n"
    @scr "# Drop the stock scenario\n\nDecision: accepted by the person\n" <> @covers

    defp narrow_fixture(root, scr) do
      config(root, @dirs ++ [statuses: @statuses])

      change(root, "a", %{
        ".openspec.yaml" => "status: in-progress\n",
        "proposal.md" => @proposal,
        "specs/verification/spec.md" => @delta,
        "contract.yaml" => @head <> @s1 <> @stock,
        "contract/order_test.exs" => @order_test,
        "contract/stock_test.exs" => @stock_test,
        "proposed/contract.yaml" => @head <> @s1,
        "proposed/contract/order_test.exs" => @order_test,
        "scr/drop-stock.md" => scr
      })

      git_init(root)
      commit(root, "fixture")
      git_out(root, ~w(rev-parse HEAD))
    end

    defp unchanged(root, head) do
      assert read(root, "contract.yaml") == @head <> @s1 <> @stock
      assert read(root, "contract/stock_test.exs") == @stock_test
      assert read(root, "proposed/contract.yaml") == @head <> @s1
      assert git_out(root, ~w(rev-parse HEAD)) == head
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1213/S1"
    test "a narrowing an accepted SCR covers drops the scenario and its test file", %{
      tmp_dir: root
    } do
      narrow_fixture(root, @scr)

      assert {:ok, %{approved: ["a"], refused: [], commit: sha}} = reapprove(root, narrow: true)
      assert is_binary(sha)
      assert read(root, "contract.yaml") == @head <> @s1
      assert read(root, "contract/order_test.exs") == @order_test
      refute File.exists?(Path.join(root, "openspec/changes/a/contract/stock_test.exs"))
      refute File.exists?(Path.join(root, "openspec/changes/a/proposed/contract.yaml"))

      message = git_out(root, ~w(log -1 --format=%B))
      assert message =~ "Approval-Kind: narrowing\n"
      assert message =~ "Amends: a"
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1213/S2"
    test "a narrowing that is not one person's run on one change is refused", %{
      tmp_dir: root
    } do
      head = narrow_fixture(root, @scr)

      assert {:ok, %{approved: [], fixes: ["approve.narrow_actor"]}} =
               reapprove(root, narrow: true, by: :orchestrator)

      assert {:ok, %{approved: [], fixes: ["approve.narrow_actor"]}} =
               reapprove(root, narrow: true, actor: :agent)

      assert {:ok, %{approved: [], fixes: ["approve.narrow_actor", "approve.narrow_actor"]}} =
               Approve.approve(root, ~w(a b),
                 actor: :person,
                 narrow: true,
                 reapprove: true,
                 commit: true
               )

      unchanged(root, head)

      assert {output, status} =
               approve_task(root, ["a", "--narrow", "--reapprove", "--commit"], "agent")

      assert status != 0
      assert output =~ "GATEHOUSE_ACTOR is agent"
      assert output =~ ~r/^fix: .*--narrow/m
      unchanged(root, head)
    end

    @tag scenario: "verification/FR-1213/S3"
    test "a narrowing no accepted SCR covers is refused, naming each uncovered element", %{
      tmp_dir: root
    } do
      head = narrow_fixture(root, "# Drop the stock scenario\n\n" <> @covers)

      assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.narrow_scr"]}} =
               reapprove(root, narrow: true)

      assert reason =~ "contract.yaml#verification/FR-1008/S2"
      assert reason =~ "contract/stock_test.exs"
      unchanged(root, head)

      File.rm_rf!(root)
      File.mkdir_p!(root)

      head =
        narrow_fixture(
          root,
          String.replace(@scr, "Covers: contract/stock_test.exs\n", "")
        )

      assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.narrow_scr"]}} =
               reapprove(root, narrow: true)

      assert reason =~ "contract/stock_test.exs"
      refute reason =~ "contract.yaml#verification/FR-1008/S2"
      unchanged(root, head)
    end
  end
end
