defmodule Gatehouse.OpenSpec.ApproveAmendmentTest do
  # protects: an amendment of an approved contract only widens it, and a person narrows it by an accepted SCR (verification/FR-1212, verification/FR-1213)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Approve

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  @spec_delta """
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

  @settings [
    proposed_contract: "proposed/contract.yaml",
    proposed_contract_dir: "proposed/contract"
  ]

  @a_test "defmodule ATest do\n  test \"one\"\nend\n"

  defmodule Lenient do
    @behaviour Gatehouse.OpenSpec.ContractComparator

    @impl true
    def section(key, approved, proposed),
      do: Gatehouse.OpenSpec.ContractComparator.Lines.section(key, approved, proposed)

    @impl true
    def test_file(_path, _approved, _proposed), do: :additive
  end

  defp scenario(n, test),
    do: "  - id: verification/FR-1008/S#{n}\n    test: #{test}\n    app: demo\n"

  defp contract(scenarios, extra \\ ""),
    do: "version: 1\n" <> extra <> "scenarios:\n" <> Enum.join(scenarios)

  # A change in `status` whose approved contract and tests are `approved`,
  # with `proposed` waiting.
  defp amended(root, status, approved, proposed, settings \\ []) do
    config(root, @settings ++ settings)

    files =
      for {path, body} <- approved, into: %{}, do: {path, body}

    files =
      for {path, body} <- proposed, into: files, do: {"proposed/" <> path, body}

    change(
      root,
      "a",
      Map.merge(files, %{
        ".openspec.yaml" => "status: #{status}\n",
        "proposal.md" => @proposal,
        "specs/verification/spec.md" => @spec_delta
      })
    )

    git_init(root)
    commit(root, "fixture")
    git_out(root, ~w(rev-parse HEAD))
  end

  defp read(root, path), do: File.read!(Path.join([root, "openspec/changes/a", path]))
  defp exists?(root, path), do: File.exists?(Path.join([root, "openspec/changes/a", path]))

  defp git_out(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  defp approve_task(root, actor, argv) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.approve", #{inspect(argv)})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: [{"GATEHOUSE_ACTOR", actor}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
      stderr_to_stdout: true
    )
  end

  describe "an amendment only widens" do
    @tag scenario: "verification/FR-1212/S1"
    test "a widening amendment is approved, keeps the status and names itself", %{tmp_dir: root} do
      proposed = contract([scenario(1, "test/a_test.exs"), scenario(2, "test/b_test.exs")])
      appended = @a_test <> "defmodule ATest2 do\nend\n"

      amended(
        root,
        "in-progress",
        %{
          "contract.yaml" => contract([scenario(1, "test/a_test.exs")]),
          "contract/a_test.exs" => @a_test
        },
        %{"contract.yaml" => proposed, "contract/a_test.exs" => appended}
      )

      assert {:ok, %{approved: ["a"], commit: sha}} =
               Approve.approve(root, ~w(a), reapprove: true, commit: true, actor: :person)

      assert is_binary(sha)
      assert read(root, "contract.yaml") == proposed
      assert read(root, "contract/a_test.exs") == appended
      assert read(root, ".openspec.yaml") == "status: in-progress\n"
      refute exists?(root, "proposed")

      message = git_out(root, ~w(log -1 --format=%B))
      assert message =~ "Approval-Kind: amendment\n"
      assert message =~ "Amends: a"
    end

    @tag scenario: "verification/FR-1212/S2"
    test "an approved scenario whose test changes is refused and nothing written", %{
      tmp_dir: root
    } do
      approved = contract([scenario(1, "test/a_test.exs")])

      head =
        amended(root, "in-progress", %{"contract.yaml" => approved}, %{
          "contract.yaml" => contract([scenario(1, "test/other_test.exs")])
        })

      assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.narrows"]}} =
               Approve.approve(root, ~w(a), reapprove: true, commit: true, actor: :person)

      assert reason =~ "verification/FR-1008/S1"
      assert reason =~ "test/a_test.exs"
      assert reason =~ "test/other_test.exs"
      assert read(root, "contract.yaml") == approved
      assert git_out(root, ~w(rev-parse HEAD)) == head
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1212/S2"
    test "an approved change approved again without the flag meets the same rule", %{
      tmp_dir: root
    } do
      approved = contract([scenario(1, "test/a_test.exs")])

      amended(root, "approved", %{"contract.yaml" => approved}, %{
        "contract.yaml" => contract([scenario(1, "test/other_test.exs")])
      })

      assert {:ok, %{approved: [], fixes: ["approve.narrows"]}} =
               Approve.approve(root, ~w(a), actor: :person)

      assert read(root, "contract.yaml") == approved
    end

    @tag scenario: "verification/FR-1212/S3"
    test "a narrowed section and a test file that lost a line are each named", %{tmp_dir: root} do
      amended(
        root,
        "in-progress",
        %{
          "contract.yaml" => contract([scenario(1, "test/a_test.exs")], "non_goals: [a, b]\n"),
          "contract/a_test.exs" => @a_test
        },
        %{
          "contract.yaml" => contract([scenario(1, "test/a_test.exs")], "non_goals: [a]\n"),
          "contract/a_test.exs" => "defmodule ATest do\nend\n"
        }
      )

      assert {:ok, %{refused: [{"a", reason}], fixes: ["approve.narrows"]}} =
               Approve.approve(root, ~w(a), reapprove: true, actor: :person)

      assert reason =~ "non_goals"
      assert reason =~ "contract/a_test.exs"
      assert read(root, "contract/a_test.exs") == @a_test
      assert exists?(root, "proposed/contract.yaml")
    end

    @tag scenario: "verification/FR-1212/S4"
    test "a product's comparator judges a reformatted test file", %{tmp_dir: root} do
      yaml = contract([scenario(1, "test/a_test.exs")])
      reformatted = "defmodule ATest do\n  test(\"one\")\nend\n"
      approved = %{"contract.yaml" => yaml, "contract/a_test.exs" => @a_test}
      proposed = %{"contract.yaml" => yaml, "contract/a_test.exs" => reformatted}

      amended(root, "in-progress", approved, proposed)

      assert {:ok, %{approved: [], fixes: ["approve.narrows"]}} =
               Approve.approve(root, ~w(a), reapprove: true, actor: :person)

      File.rm_rf!(root)
      amended(root, "in-progress", approved, proposed, contract_comparator: Lenient)

      assert {:ok, %{approved: ["a"]}} =
               Approve.approve(root, ~w(a), reapprove: true, actor: :person)

      assert read(root, "contract/a_test.exs") == reformatted
    end

    @tag scenario: "verification/FR-1212/S5"
    test "an implemented change is amended only when the setting lists its status", %{
      tmp_dir: root
    } do
      statuses = ~w(draft approved in-progress implemented verified archived)
      approved = %{"contract.yaml" => contract([scenario(1, "test/a_test.exs")])}

      proposed = %{
        "contract.yaml" =>
          contract([scenario(1, "test/a_test.exs"), scenario(2, "test/b_test.exs")])
      }

      amended(root, "implemented", approved, proposed, statuses: statuses)

      assert {:ok, %{approved: [], fixes: ["approve.not_draft"]}} =
               Approve.approve(root, ~w(a), reapprove: true, actor: :person)

      File.rm_rf!(root)

      amended(root, "implemented", approved, proposed,
        statuses: statuses,
        reapprove_statuses: ["in-progress", "implemented"]
      )

      assert {:ok, %{approved: ["a"]}} =
               Approve.approve(root, ~w(a), reapprove: true, actor: :person)

      assert read(root, ".openspec.yaml") == "status: implemented\n"
      assert read(root, "contract.yaml") == proposed["contract.yaml"]
    end
  end

  describe "a person narrows by an accepted SCR" do
    @scr """
    # SCR-001: drop the second scenario

    Decision: accepted by the owner

    Covers: contract.yaml#verification/FR-1008/S2
    Covers: contract/b_test.exs
    """

    defp narrowing(root, scr) do
      amended(
        root,
        "in-progress",
        %{
          "contract.yaml" =>
            contract([scenario(1, "test/a_test.exs"), scenario(2, "test/b_test.exs")]),
          "contract/a_test.exs" => @a_test,
          "contract/b_test.exs" => "defmodule BTest do\nend\n",
          "scr/001-drop.md" => scr
        },
        %{
          "contract.yaml" => contract([scenario(1, "test/a_test.exs")]),
          "contract/a_test.exs" => @a_test
        }
      )
    end

    @tag scenario: "verification/FR-1213/S1"
    test "a covered narrowing is approved and the dropped file removed", %{tmp_dir: root} do
      narrowing(root, @scr)

      assert {:ok, %{approved: ["a"], commit: sha}} =
               Approve.approve(root, ~w(a),
                 narrow: true,
                 reapprove: true,
                 commit: true,
                 actor: :person
               )

      assert is_binary(sha)
      refute read(root, "contract.yaml") =~ "verification/FR-1008/S2"
      refute exists?(root, "contract/b_test.exs")
      assert read(root, "contract/a_test.exs") == @a_test

      message = git_out(root, ~w(log -1 --format=%B))
      assert message =~ "Approval-Kind: narrowing\n"
      assert message =~ "Amends: a"
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1213/S1"
    test "without --narrow the same tree is refused as narrower", %{tmp_dir: root} do
      narrowing(root, @scr)

      assert {:ok, %{refused: [{"a", reason}], fixes: ["approve.narrows"]}} =
               Approve.approve(root, ~w(a), reapprove: true, actor: :person)

      assert reason =~ "drops verification/FR-1008/S2"
      assert exists?(root, "contract/b_test.exs")
    end

    @tag scenario: "verification/FR-1213/S2"
    test "the orchestrator, an agent or two changes are refused", %{tmp_dir: root} do
      head = narrowing(root, @scr)

      for opts <- [
            [by: :orchestrator, actor: :person],
            [by: :person, actor: :agent],
            [by: :person, actor: :runner]
          ] do
        assert {:error, reason} =
                 Approve.approve(
                   root,
                   ~w(a),
                   [narrow: true, reapprove: true, commit: true] ++ opts
                 )

        assert reason =~ "--narrow"
      end

      assert {:error, _} =
               Approve.approve(root, ~w(a b), narrow: true, reapprove: true, actor: :person)

      assert {output, status} =
               approve_task(root, "agent", ["a", "--narrow", "--reapprove", "--commit"])

      assert status != 0
      assert output =~ Gatehouse.Refusal.fix("approve.narrow_actor")

      assert {output, status} =
               approve_task(root, "", ["a", "--narrow", "--reapprove", "--by", "orchestrator"])

      assert status != 0
      assert output =~ Gatehouse.Refusal.fix("approve.narrow_actor")
      assert git_out(root, ~w(rev-parse HEAD)) == head
      assert exists?(root, "contract/b_test.exs")
    end

    @tag scenario: "verification/FR-1213/S3"
    test "an SCR that is not accepted, or covers too little, is refused naming what it misses",
         %{tmp_dir: root} do
      narrowing(root, String.replace(@scr, "Decision: accepted by the owner\n", ""))

      assert {:ok, %{refused: [{"a", reason}], fixes: ["approve.narrow_scr"]}} =
               Approve.approve(root, ~w(a), narrow: true, reapprove: true, actor: :person)

      assert reason =~ "contract.yaml#verification/FR-1008/S2"
      assert reason =~ "contract/b_test.exs"

      File.rm_rf!(root)
      narrowing(root, String.replace(@scr, "Covers: contract/b_test.exs\n", ""))

      assert {:ok, %{refused: [{"a", reason}], fixes: ["approve.narrow_scr"]}} =
               Approve.approve(root, ~w(a), narrow: true, reapprove: true, actor: :person)

      assert reason =~ "contract/b_test.exs"
      refute reason =~ "FR-1008/S2"
      assert exists?(root, "contract/b_test.exs")
    end
  end
end
