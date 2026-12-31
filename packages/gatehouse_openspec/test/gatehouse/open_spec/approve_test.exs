defmodule Gatehouse.OpenSpec.ApproveTest do
  # protects: approval by name validates first, moves the proposed contract and refuses an agent or a runner without a rule (verification/FR-1008)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Approve, ProposedContract, Tree}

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
  """

  defp valid(root, id, files \\ %{}) do
    change(
      root,
      id,
      Map.merge(%{"proposal.md" => @proposal, "specs/verification/spec.md" => @spec_delta}, files)
    )
  end

  defp status(root, id),
    do: File.read!(Path.join(root, "openspec/changes/#{id}/.openspec.yaml"))

  defp git_out(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  defp approve_task(root, actor, argv \\ ["a", "--commit"]) do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.approve", #{inspect(argv)})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env:
        Gatehouse.Tests.ChildEnv.env([
          {"GATEHOUSE_ACTOR", actor},
          {"FIXTURE_ROOT", root},
          {"MIX_ENV", "test"}
        ]),
      stderr_to_stdout: true
    )
  end

  defp fixture(root, ids) do
    config(root, [])
    for id <- ids, do: valid(root, id)
    git_init(root)
    commit(root, "fixture")
  end

  @tag scenario: "verification/FR-1008/S1"
  test "three valid drafts are approved in one commit naming the person", %{tmp_dir: root} do
    fixture(root, ~w(a b c))

    assert {:ok, %{approved: ~w(a b c), refused: [], commit: sha}} =
             Approve.approve(root, ~w(a b c), commit: true, actor: :person)

    for id <- ~w(a b c), do: assert(status(root, id) == "status: approved\n")

    assert git_out(root, ~w(rev-list --count HEAD)) == "2\n"
    assert git_out(root, ~w(rev-parse HEAD)) == sha <> "\n"
    message = git_out(root, ~w(log -1 --format=%B))
    assert message =~ "Approve a, b, c"
    assert message =~ "Approved-By: person\n"
    assert message =~ "Approval-Rule: by-name\n"
    assert message =~ "Person: t <t@example.com>"
    assert git_out(root, ~w(status --porcelain)) == ""
  end

  @tag scenario: "verification/FR-1008/S2"
  test "a draft the validator refuses is named with its reason and stays a draft, the rest approved",
       %{tmp_dir: root} do
    config(root, [])
    valid(root, "a")
    valid(root, "b")
    change(root, "bad", %{"proposal.md" => @proposal})
    git_init(root)
    commit(root, "fixture")

    assert {:ok, %{approved: ~w(a b), refused: [{"bad", reason}]}} =
             Approve.approve(root, ~w(a bad b), commit: true, actor: :person)

    assert reason =~ "openspec validate --strict"
    assert reason =~ "at least one delta"
    assert status(root, "bad") == "status: draft\n"
    assert status(root, "a") == "status: approved\n"
    refute git_out(root, ~w(log -1 --format=%B)) =~ "bad"
  end

  @tag scenario: "verification/FR-1008/S2"
  test "a change the status check refuses, or no change, is named and left", %{tmp_dir: root} do
    fixture(root, ~w(a))
    valid(root, "done", %{".openspec.yaml" => "status: in-progress\n"})
    valid(root, "odd", %{".openspec.yaml" => "status: proposed\n"})

    assert {:ok, %{approved: [], refused: refused}} =
             Approve.approve(root, ~w(done odd ghost), actor: :person)

    assert {"done", "is in-progress; only a draft is approved"} in refused
    assert {"ghost", "no open change named ghost"} in refused
    assert {"odd", "status check: " <> _} = List.keyfind(refused, "odd", 0)
    assert status(root, "odd") == "status: proposed\n"
  end

  test "a draft with ticked work is approved: the approval is what the status check asks for", %{
    tmp_dir: root
  } do
    fixture(root, ~w(a))
    valid(root, "a", %{"tasks.md" => "## 1. A\n\n- [x] 1.1 Done.\n"})

    assert {:ok, %{approved: ["a"], refused: []}} = Approve.approve(root, ~w(a), actor: :person)
    assert status(root, "a") == "status: approved\n"
  end

  describe "an agent or the runner" do
    @tag scenario: "verification/FR-1008/S3"
    test "the command refuses GATEHOUSE_ACTOR=agent and runner and changes no metadata", %{
      tmp_dir: root
    } do
      fixture(root, ~w(a))

      for actor <- ~w(agent runner) do
        {output, status} = approve_task(root, actor)
        assert status != 0
        assert output =~ "GATEHOUSE_ACTOR is #{actor}; only a person approves here"
        assert status(root, "a") == "status: draft\n"
      end

      assert {output, 0} = approve_task(root, "")
      assert output =~ "approved a"
      assert status(root, "a") == "status: approved\n"
    end

    @tag scenario: "verification/FR-1008/S3"
    test "the library refuses an agent, and the runner except by a rule naming the person", %{
      tmp_dir: root
    } do
      fixture(root, ~w(a))

      assert {:error, "GATEHOUSE_ACTOR is agent" <> _} =
               Approve.approve(root, ~w(a), actor: :agent, by: {:rule, "loop.plan_approval=auto"})

      assert {:error, "GATEHOUSE_ACTOR is runner" <> _} =
               Approve.approve(root, ~w(a), actor: :runner)

      assert {:error, reason} =
               Approve.approve(root, ~w(a),
                 actor: :runner,
                 by: {:rule, "loop.plan_approval=auto"}
               )

      assert reason =~ "person:"
      assert status(root, "a") == "status: draft\n"
    end

    test "the runner lands a plan by the person's rule, naming the rule and the person", %{
      tmp_dir: root
    } do
      fixture(root, ~w(a))

      assert {:ok, %{approved: ["a"]}} =
               Approve.approve(root, ~w(a),
                 actor: :runner,
                 by: {:rule, "loop.plan_approval=auto"},
                 person: "Owner <owner@example.com>",
                 commit: true,
                 trailers: [{"Reviewer-Session", "s-1"}]
               )

      message = git_out(root, ~w(log -1 --format=%B))
      assert message =~ "Approved-By: runner\n"
      assert message =~ "Approval-Rule: loop.plan_approval=auto\n"
      assert message =~ "Person: Owner <owner@example.com>\n"
      assert message =~ "Reviewer-Session: s-1"
    end
  end

  @tag scenario: "verification/FR-1008/S4"
  test "the approval commit moves the proposed contract into contract.yaml and sets the status",
       %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")

    valid(root, "a", %{
      "proposed/contract.yaml" =>
        "scenarios:\n  - id: verification/FR-1008/S1\n    test: test/a_test.exs\n    app: demo\n"
    })

    git_init(root)
    commit(root, "fixture")

    assert {:ok, %{approved: ["a"], commit: sha}} =
             Approve.approve(root, ~w(a), commit: true, actor: :person)

    dir = Path.join(root, "openspec/changes/a")
    assert File.read!(Path.join(dir, "contract.yaml")) =~ "verification/FR-1008/S1"
    refute File.exists?(Path.join(dir, "proposed"))

    assert git_out(root, ["show", "--no-renames", "--name-status", "--format=", sha])
           |> String.split("\n", trim: true)
           |> Enum.sort() ==
             Enum.sort([
               "M\topenspec/changes/a/.openspec.yaml",
               "A\topenspec/changes/a/contract.yaml",
               "D\topenspec/changes/a/proposed/contract.yaml"
             ])
  end

  @tag scenario: "verification/FR-1033/S1"
  test "a proposed contract the check refuses is named and nothing moves", %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")
    proposed = "scenarios:\n  - id: verification/FR-1033/S9\n    test: test/a_test.exs\n"
    valid(root, "a", %{"proposed/contract.yaml" => proposed})

    assert {:ok, %{approved: [], refused: [{"a", reason}]}} =
             Approve.approve(root, ~w(a), actor: :person)

    assert reason =~ "proposed contract: a: openspec/changes/a/proposed/contract.yaml"
    assert reason =~ "verification/FR-1033/S9"
    assert status(root, "a") == "status: draft\n"
    assert File.read!(Path.join(root, "openspec/changes/a/proposed/contract.yaml")) == proposed
  end

  @named_proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - `Demo.Thing` gains a field, tested in the `demo` app.
  """

  defp contract(app, resources \\ []) do
    rows = Enum.map_join(resources, "", &"  - module: #{&1}\n    domain: Demo\n")
    resources = if rows == "", do: "resources: []\n", else: "resources:\n" <> rows

    resources <>
      "scenarios:\n  - id: verification/FR-1008/S1\n    test: test/a_test.exs\n    app: #{app}\n"
  end

  @tag scenario: "verification/FR-1008/S6"
  test "the orchestrator approves a contained draft and leaves a critical one to the person", %{
    tmp_dir: root
  } do
    config(root, proposed_contract: "proposed/contract.yaml")

    files = %{
      "proposal.md" => @named_proposal,
      "proposed/contract.yaml" => contract("demo", ~w(Demo.Thing))
    }

    valid(root, "a", Map.put(files, ".openspec.yaml", "status: draft\nblast_radius: contained\n"))
    valid(root, "b", Map.put(files, ".openspec.yaml", "status: draft\nblast_radius: critical\n"))
    git_init(root)
    commit(root, "fixture")

    assert {:ok, %{approved: ["a"], refused: [{"b", reason}], commit: sha}} =
             Approve.approve(root, ~w(a b), by: :orchestrator, actor: :person, commit: true)

    assert is_binary(sha)
    assert reason =~ "the person's to decide"
    assert reason =~ "blast_radius: critical"
    message = git_out(root, ~w(log -1 --format=%B))
    assert message =~ "Approved-By: orchestrator\n"
    assert message =~ "Approval-Rule: outside-the-escalation-list\n"
    assert message =~ "Person: t <t@example.com>"
    assert status(root, "b") == "status: draft\nblast_radius: critical\n"
    assert File.regular?(Path.join(root, "openspec/changes/b/proposed/contract.yaml"))
  end

  @tag scenario: "verification/FR-1008/S1"
  test "two long-named contained drafts commit as one, under a hook holding the subject to 72", %{
    tmp_dir: root
  } do
    config(root, proposed_contract: "proposed/contract.yaml")
    ids = ~w(close-the-push-guard-and-worktree-gaps schedule-the-debt-before-its-dates)

    files = %{
      ".openspec.yaml" => "status: draft\nblast_radius: contained\n",
      "proposal.md" => @named_proposal,
      "proposed/contract.yaml" => contract("demo")
    }

    for id <- ids, do: valid(root, id, files)
    git_init(root)
    commit(root, "fixture")

    # The commit-msg rule of docs/commit-conventions.md: subject and body
    # lines at most 72 columns.
    hook = Path.join(root, ".git/hooks/commit-msg")

    File.write!(hook, """
    #!/bin/sh
    awk 'length($0) > 72 { print "commit-msg: line " NR " is " length($0); bad = 1 } END { exit bad }' "$1"
    """)

    File.chmod!(hook, 0o755)

    assert {:ok, %{approved: approved, refused: [], commit: sha}} =
             Approve.approve(root, ids, by: :orchestrator, actor: :person, commit: true)

    assert Enum.sort(approved) == Enum.sort(ids)
    assert git_out(root, ~w(rev-parse HEAD)) == sha <> "\n"
    message = git_out(root, ~w(log -1 --format=%B))
    assert message =~ ~r/\AApprove 2 changes\n\n- close-the-push-guard-and-worktree-gaps\n/
    assert message =~ "- schedule-the-debt-before-its-dates\n"
    assert message =~ "Approved-By: orchestrator\n"

    for id <- ids do
      assert status(root, id) == "status: approved\nblast_radius: contained\n"
      assert File.regular?(Path.join(root, "openspec/changes/#{id}/contract.yaml"))
    end

    assert git_out(root, ~w(status --porcelain)) == ""
  end

  @tag timeout: 180_000
  test "the orchestrator leaves the principles, the settings and a widened contract to the person",
       %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")
    named = %{"proposal.md" => @named_proposal, "proposed/contract.yaml" => contract("demo")}
    patch = "--- a/openspec/principles.md\n+++ b/openspec/principles.md\n@@ -1 +1 @@\n-a\n+b\n"
    valid(root, "principles", Map.put(named, "principle-x.patch", patch))

    valid(
      root,
      "settings",
      Map.put(named, "tasks.md", "- [ ] 1.1 Set `openspec: [streams:]` in `.gatehouse.exs`\n")
    )

    valid(
      root,
      "resource",
      Map.put(named, "proposed/contract.yaml", contract("demo", ~w(Other.Thing)))
    )

    valid(root, "app", Map.put(named, "proposed/contract.yaml", contract("other_app")))
    git_init(root)
    commit(root, "fixture")

    ids = ~w(principles settings resource app)

    assert {:ok, %{approved: [], refused: refused}} =
             Approve.approve(root, ids, by: :orchestrator, actor: :person)

    refused = Map.new(refused)
    assert refused["principles"] =~ "edits the principles (openspec/principles.md)"
    assert refused["settings"] =~ "edits the OpenSpec settings"

    assert refused["resource"] =~
             "it names in its proposed contract the resource Other.Thing, which its proposal does not"

    assert refused["app"] =~
             "it names in its proposed contract the app other_app, which its proposal does not"

    assert {:ok, %{approved: approved}} = Approve.approve(root, ids, actor: :person)
    assert Enum.sort(approved) == Enum.sort(ids)
  end

  @tag scenario: "verification/FR-1049/S1"
  test "a widened contract's reason reads as one clause after \"it\"", %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")

    valid(root, "a", %{
      ".openspec.yaml" => "status: draft\nblast_radius: contained\n",
      "proposal.md" => @named_proposal,
      "proposed/contract.yaml" => contract("lagrange_x")
    })

    git_init(root)
    commit(root, "fixture")

    assert {output, status} = approve_task(root, "", ["a", "--by", "orchestrator"])
    assert status != 0

    assert output =~
             "the person's to decide: it names in its proposed contract the app lagrange_x, which its proposal does not"

    refute output =~ "it its"
  end

  describe "--check" do
    defp widened_fixture(root) do
      config(root, proposed_contract: "proposed/contract.yaml")
      named = %{"proposal.md" => @named_proposal, "proposed/contract.yaml" => contract("demo")}
      valid(root, "named", named)
      valid(root, "widened", Map.put(named, "proposed/contract.yaml", contract("other_app")))
      git_init(root)
      commit(root, "fixture")
    end

    test "names an unmentioned app, exits non-zero and writes nothing, for an agent too", %{
      tmp_dir: root
    } do
      widened_fixture(root)
      head = git_out(root, ~w(rev-parse HEAD))

      for actor <- ["", "agent"] do
        assert {output, status} =
                 approve_task(root, actor, ["named", "widened", "--by", "orchestrator", "--check"])

        assert status != 0
        assert output =~ "would approve named"
        assert output =~ "1 would not be approved"

        assert output =~
                 "widened  the person's to decide: it names in its proposed contract the app other_app"
      end

      assert status(root, "named") == "status: draft\n"
      assert status(root, "widened") == "status: draft\n"
      assert File.regular?(Path.join(root, "openspec/changes/named/proposed/contract.yaml"))
      assert git_out(root, ~w(rev-parse HEAD)) == head
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    test "exits 0 when every change would be approved, and takes no --commit", %{tmp_dir: root} do
      widened_fixture(root)

      assert {output, 0} =
               approve_task(root, "agent", ["named", "--by", "orchestrator", "--check"])

      assert output =~ "would approve named"
      assert status(root, "named") == "status: draft\n"

      assert {output, status} = approve_task(root, "", ["named", "--check", "--commit"])
      assert status != 0
      assert output =~ "--check writes nothing, so it takes no --commit"
    end
  end

  test "the command takes --by orchestrator and refuses another value", %{tmp_dir: root} do
    fixture(root, ~w(a))
    assert {output, 0} = approve_task(root, "", ["a", "--commit", "--by", "orchestrator"])
    assert output =~ "approved a"
    assert git_out(root, ~w(log -1 --format=%B)) =~ "Approved-By: orchestrator\n"
    assert {output, status} = approve_task(root, "", ["a", "--by", "agent"])
    assert status != 0
    assert output =~ "--by is person or orchestrator"
  end

  describe "a proposed file the approval would not move" do
    @proposed "scenarios:\n  - id: verification/FR-1008/S1\n    test: test/a_test.exs\n    app: demo\n"

    defp unmoved_fixture(root, settings, files) do
      config(root, settings)
      valid(root, "a", files)
      git_init(root)
      commit(root, "fixture")
      git_out(root, ~w(rev-parse HEAD))
    end

    defp files_of(root),
      do:
        Path.wildcard(Path.join(root, "openspec/changes/a/**/*"), match_dot: true)
        |> Enum.filter(&File.regular?/1)
        |> Enum.map(&Path.relative_to(&1, root))
        |> Enum.sort()

    @tag scenario: "verification/FR-1210/S1"
    test "with no proposed_contract: setting, a proposed contract refuses the change", %{
      tmp_dir: root
    } do
      head = unmoved_fixture(root, [], %{"proposed/contract.yaml" => @proposed})
      before = files_of(root)

      assert {output, status} = approve_task(root, "", ["a", "--commit"])
      assert status != 0
      assert output =~ ~r/^\s*a\s+proposed\/contract.yaml would stay where it is/m
      assert output =~ "proposed_contract:"
      assert output =~ ~r/^fix: /m
      refute output =~ "approved a"
      assert status(root, "a") == "status: draft\n"
      assert files_of(root) == before
      assert git_out(root, ~w(rev-parse HEAD)) == head

      assert {:ok, %{approved: [], fixes: ["approve.proposed_unmoved"]}} =
               Approve.approve(root, ~w(a), actor: :person, check: true)
    end

    @tag scenario: "verification/FR-1210/S2"
    test "a test directory no setting moves refuses the change", %{tmp_dir: root} do
      unmoved_fixture(root, [proposed_contract: "proposed/contract.yaml"], %{
        "proposed/contract.yaml" => @proposed,
        "proposed/contract/order_test.exs" => "defmodule OrderTest do\nend\n"
      })

      before = files_of(root)

      assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.proposed_unmoved"]}} =
               Approve.approve(root, ~w(a), actor: :person, commit: true)

      assert reason =~ "proposed/contract/order_test.exs"
      assert reason =~ "proposed_contract_dir:"
      assert status(root, "a") == "status: draft\n"
      assert files_of(root) == before
    end

    @tag scenario: "verification/FR-1210/S3"
    test "a draft with nothing proposed is approved with no setting", %{tmp_dir: root} do
      unmoved_fixture(root, [], %{})

      assert {:ok, %{approved: ["a"], refused: []}} =
               Approve.approve(root, ~w(a), actor: :person, commit: true)

      assert status(root, "a") == "status: approved\n"
    end
  end

  describe "a proposed contract's test directory" do
    @dirs [
      proposed_contract: "proposed/contract.yaml",
      proposed_contract_dir: "proposed/contract"
    ]
    @order_test "defmodule OrderTest do\n  test \"orders\", do: :ok\nend\n"
    @stock_test "defmodule StockTest do\n  test \"stock\", do: :ok\nend\n"

    @tag scenario: "verification/FR-1211/S1"
    test "the yaml and its tests move in one commit", %{tmp_dir: root} do
      unmoved_fixture(root, @dirs, %{
        "proposed/contract.yaml" => @proposed,
        "proposed/contract/order_test.exs" => @order_test,
        "proposed/contract/stock/stock_test.exs" => @stock_test
      })

      assert {output, 0} = approve_task(root, "", ["a", "--commit"])
      assert output =~ "approved a"

      dir = Path.join(root, "openspec/changes/a")
      assert File.read!(Path.join(dir, "contract.yaml")) == @proposed
      assert File.read!(Path.join(dir, "contract/order_test.exs")) == @order_test
      assert File.read!(Path.join(dir, "contract/stock/stock_test.exs")) == @stock_test
      refute File.exists?(Path.join(dir, "proposed"))

      assert git_out(root, ["show", "--no-renames", "--name-status", "--format=", "HEAD"])
             |> String.split("\n", trim: true)
             |> Enum.sort() ==
               Enum.sort([
                 "M\topenspec/changes/a/.openspec.yaml",
                 "A\topenspec/changes/a/contract.yaml",
                 "A\topenspec/changes/a/contract/order_test.exs",
                 "A\topenspec/changes/a/contract/stock/stock_test.exs",
                 "D\topenspec/changes/a/proposed/contract.yaml",
                 "D\topenspec/changes/a/proposed/contract/order_test.exs",
                 "D\topenspec/changes/a/proposed/contract/stock/stock_test.exs"
               ])

      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1211/S2"
    test "a first approval whose contract/ exists is refused and nothing moves", %{tmp_dir: root} do
      head =
        unmoved_fixture(root, @dirs, %{
          "proposed/contract.yaml" => @proposed,
          "proposed/contract/order_test.exs" => @order_test,
          "contract/stock_test.exs" => @stock_test
        })

      before = files_of(root)

      assert {:ok,
              %{approved: [], refused: [{"a", reason}], fixes: ["approve.contract_dir_exists"]}} =
               Approve.approve(root, ~w(a), actor: :person, commit: true)

      assert reason =~ "contract/ already exists"
      refute File.exists?(Path.join(root, "openspec/changes/a/contract.yaml"))
      assert files_of(root) == before
      assert status(root, "a") == "status: draft\n"
      assert git_out(root, ~w(rev-parse HEAD)) == head
    end
  end

  describe "--reapprove" do
    @old_contract "scenarios:\n  - id: verification/FR-1008/S1\n    test: test/a_test.exs\n    app: demo\n"
    # An amendment only widens (verification/FR-1212): it keeps the approved scenario and adds a key.
    @amended_contract "version: 2\n" <> @old_contract

    # An in-progress change whose amended contract waits in proposed/.
    defp in_progress_fixture(root) do
      config(root, proposed_contract: "proposed/contract.yaml")

      valid(root, "a", %{
        ".openspec.yaml" => "status: in-progress\n",
        "contract.yaml" => @old_contract,
        "proposed/contract.yaml" => @amended_contract
      })

      git_init(root)
      commit(root, "fixture")
      git_out(root, ~w(rev-parse HEAD))
    end

    defp contract_of(root), do: File.read!(Path.join(root, "openspec/changes/a/contract.yaml"))

    @tag scenario: "verification/FR-1103/S1"
    test "re-approval moves the amended contract and keeps the status in-progress", %{
      tmp_dir: root
    } do
      in_progress_fixture(root)

      assert {output, 0} = approve_task(root, "", ["a", "--reapprove", "--commit"])
      assert output =~ "approved a"
      assert contract_of(root) == @amended_contract
      refute File.exists?(Path.join(root, "openspec/changes/a/proposed"))
      assert status(root, "a") == "status: in-progress\n"
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1103/S2"
    test "without the flag an in-progress change is refused, nothing written, the fix names it",
         %{tmp_dir: root} do
      head = in_progress_fixture(root)

      assert {output, status} = approve_task(root, "", ["a", "--commit"])
      assert status != 0
      assert output =~ "is in-progress"
      assert output =~ ~r/^fix: .*--reapprove/m
      assert contract_of(root) == @old_contract
      assert status(root, "a") == "status: in-progress\n"
      assert git_out(root, ~w(rev-parse HEAD)) == head
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1103/S3"
    test "an agent is refused with --reapprove and nothing is written", %{tmp_dir: root} do
      head = in_progress_fixture(root)

      assert {output, status} = approve_task(root, "agent", ["a", "--reapprove", "--commit"])
      assert status != 0
      assert output =~ "GATEHOUSE_ACTOR is agent"
      assert contract_of(root) == @old_contract
      assert status(root, "a") == "status: in-progress\n"
      assert git_out(root, ~w(rev-parse HEAD)) == head

      assert {:error, "GATEHOUSE_ACTOR is agent" <> _} =
               Approve.approve(root, ~w(a), actor: :agent, reapprove: true)

      assert contract_of(root) == @old_contract
    end

    test "a draft named with --reapprove is approved as a draft", %{tmp_dir: root} do
      fixture(root, ~w(b))

      assert {:ok, %{approved: ["b"]}} =
               Approve.approve(root, ~w(b), actor: :person, reapprove: true)

      assert status(root, "b") == "status: approved\n"
    end
  end

  describe "a proposed file left unmoved, refused with nothing written" do
    @fr1008_contract "scenarios:\n  - id: verification/FR-1008/S1\n    test: test/a_test.exs\n    app: demo\n"

    @tag scenario: "verification/FR-1210/S1"
    test "with no proposed_contract setting a proposed contract is refused and nothing written",
         %{tmp_dir: root} do
      config(root, [])
      valid(root, "a", %{"proposed/contract.yaml" => @fr1008_contract})
      git_init(root)
      commit(root, "fixture")
      head = git_out(root, ~w(rev-parse HEAD))

      assert {output, status} = approve_task(root, "", ["a", "--commit"])
      assert status != 0
      assert output =~ "openspec/changes/a/proposed/contract.yaml"
      assert output =~ "proposed_contract:"
      refute output =~ "approved a"
      assert status(root, "a") == "status: draft\n"
      assert File.regular?(Path.join(root, "openspec/changes/a/proposed/contract.yaml"))
      assert git_out(root, ~w(rev-parse HEAD)) == head
    end

    @tag scenario: "verification/FR-1210/S2"
    test "a test directory with no setting for it is refused and nothing written", %{
      tmp_dir: root
    } do
      config(root, proposed_contract: "proposed/contract.yaml")

      valid(root, "a", %{
        "proposed/contract.yaml" => @fr1008_contract,
        "proposed/contract/order_test.exs" => "defmodule OrderTest do\nend\n"
      })

      assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.proposed_unmoved"]}} =
               Approve.approve(root, ~w(a), actor: :person)

      assert reason =~ "proposed/contract/order_test.exs"
      assert reason =~ "proposed_contract_dir:"
      assert status(root, "a") == "status: draft\n"
      assert File.regular?(Path.join(root, "openspec/changes/a/proposed/contract.yaml"))
      refute File.exists?(Path.join(root, "openspec/changes/a/contract.yaml"))
    end

    @tag scenario: "verification/FR-1210/S3"
    test "with nothing proposed a draft is approved as before", %{tmp_dir: root} do
      config(root, [])
      valid(root, "a")

      assert {:ok, %{approved: ["a"], refused: []}} = Approve.approve(root, ~w(a), actor: :person)
      assert status(root, "a") == "status: approved\n"
    end
  end

  describe "the moves of a proposed test directory" do
    defp with_tests(root, files) do
      config(root,
        proposed_contract: "proposed/contract.yaml",
        proposed_contract_dir: "proposed/contract"
      )

      valid(root, "a", Map.merge(%{"proposed/contract.yaml" => @fr1008_contract}, files))
      git_init(root)
      commit(root, "fixture")
    end

    @tag scenario: "verification/FR-1211/S1"
    test "the yaml and its tests move in one commit", %{tmp_dir: root} do
      with_tests(root, %{
        "proposed/contract/a_test.exs" => "defmodule ATest do\nend\n",
        "proposed/contract/b_test.exs" => "defmodule BTest do\nend\n"
      })

      assert {:ok, %{approved: ["a"], commit: sha}} =
               Approve.approve(root, ~w(a), commit: true, actor: :person)

      dir = Path.join(root, "openspec/changes/a")
      refute File.exists?(Path.join(dir, "proposed"))
      assert File.read!(Path.join(dir, "contract/b_test.exs")) == "defmodule BTest do\nend\n"

      assert git_out(root, ["show", "--no-renames", "--name-status", "--format=", sha])
             |> String.split("\n", trim: true)
             |> Enum.sort() ==
               Enum.sort([
                 "M\topenspec/changes/a/.openspec.yaml",
                 "A\topenspec/changes/a/contract.yaml",
                 "A\topenspec/changes/a/contract/a_test.exs",
                 "A\topenspec/changes/a/contract/b_test.exs",
                 "D\topenspec/changes/a/proposed/contract.yaml",
                 "D\topenspec/changes/a/proposed/contract/a_test.exs",
                 "D\topenspec/changes/a/proposed/contract/b_test.exs"
               ])

      refute git_out(root, ~w(log -1 --format=%B)) =~ "Approval-Kind"
    end

    @tag scenario: "verification/FR-1211/S2"
    test "a first approval whose target directory exists is refused and nothing moves", %{
      tmp_dir: root
    } do
      with_tests(root, %{
        "proposed/contract/a_test.exs" => "defmodule ATest do\nend\n",
        "contract/old_test.exs" => "defmodule OldTest do\nend\n"
      })

      assert {:ok,
              %{approved: [], refused: [{"a", reason}], fixes: ["approve.contract_dir_exists"]}} =
               Approve.approve(root, ~w(a), commit: true, actor: :person)

      assert reason =~ "contract/ already exists"
      assert git_out(root, ~w(status --porcelain)) == ""
      assert status(root, "a") == "status: draft\n"
    end
  end

  describe "the tests a proposed contract names" do
    @named_test "scenarios:\n  - id: verification/FR-1008/S1\n    test: contract/a_test.exs\n    app: demo\n"
    @a_test "defmodule ATest do\nend\n"

    defp named_tests(root, files, more \\ []) do
      config(root,
        proposed_contract: "proposed/contract.yaml",
        proposed_contract_dir: "proposed/contract"
      )

      valid(root, "a", Map.merge(%{"proposed/contract.yaml" => @named_test}, files))
      for id <- more, do: valid(root, id)
      git_init(root)
      commit(root, "fixture")
      git_out(root, ~w(rev-parse HEAD))
    end

    @tag scenario: "verification/FR-1114/S2"
    test "a named test the folder lacks refuses its change, and the other is approved", %{
      tmp_dir: root
    } do
      named_tests(root, %{"proposed/contract/b_test.exs" => @a_test}, ~w(b))
      before = files_of(root)

      assert {:ok, %{approved: ["b"], refused: [{"a", reason}]}} =
               Approve.approve(root, ~w(a b), actor: :person, commit: true)

      assert reason =~ "names the test contract/a_test.exs"
      assert files_of(root) == before
      assert status(root, "a") == "status: draft\n"
      assert status(root, "b") == "status: approved\n"
    end

    @tag scenario: "verification/FR-1114/S2"
    test "the check names the missing test and the empty folder, and passes a held one", %{
      tmp_dir: root
    } do
      named_tests(root, %{})
      settings = Gatehouse.OpenSpec.settings(root)

      findings = fn ->
        [change] = Tree.load(root, settings).changes
        for f <- ProposedContract.change_findings(root, settings, change), do: f.message
      end

      assert [missing] = findings.()
      assert missing =~ "names the test contract/a_test.exs, and proposed/contract/ does not"

      folder = Path.join(root, "openspec/changes/a/proposed/contract")
      File.mkdir_p!(folder)
      assert [empty, ^missing] = findings.()
      assert empty =~ "has an empty tests folder proposed/contract/"

      File.write!(Path.join(folder, "a_test.exs"), @a_test)
      assert findings.() == []
    end
  end

  describe "the tests that move with their contract" do
    @tag scenario: "verification/FR-1114/S1"
    test "the approval commit holds the contract and the test it names", %{tmp_dir: root} do
      named_tests(root, %{"proposed/contract/a_test.exs" => @a_test})

      assert {:ok, %{approved: ["a"], commit: sha}} =
               Approve.approve(root, ~w(a), actor: :person, commit: true)

      dir = "openspec/changes/a"
      assert git_out(root, ["show", "#{sha}:#{dir}/contract.yaml"]) == @named_test
      assert git_out(root, ["show", "#{sha}:#{dir}/contract/a_test.exs"]) == @a_test
      refute File.exists?(Path.join([root, dir, "proposed"]))
      assert status(root, "a") == "status: approved\n"
    end

    @tag scenario: "verification/FR-1114/S3"
    test "a contract/ folder already there refuses the change and nothing moves", %{
      tmp_dir: root
    } do
      named_tests(root, %{
        "proposed/contract/a_test.exs" => @a_test,
        "contract/old_test.exs" => @a_test
      })

      before = files_of(root)

      assert {:ok, %{approved: [], refused: [{"a", reason}]}} =
               Approve.approve(root, ~w(a), actor: :person, commit: true)

      assert reason =~ "contract/ already exists"
      assert files_of(root) == before
      assert git_out(root, ~w(status --porcelain)) == ""
    end
  end

  describe "a person's autonomy" do
    defp autonomies(root) do
      config(root, [])

      for {id, autonomy} <- [{"a", "attended"}, {"b", "human-authored"}, {"c", "human"}],
          do: valid(root, id, %{".openspec.yaml" => contained(autonomy)})

      git_init(root)
      commit(root, "fixture")
    end

    defp contained(autonomy),
      do: "status: draft\nblast_radius: contained\nautonomy: #{autonomy}\n"

    @tag scenario: "verification/FR-1115/S1"
    test "the orchestrator approves the attended draft and leaves the person's", %{tmp_dir: root} do
      autonomies(root)

      assert {output, exit} =
               approve_task(root, "", ~w(a b c --by orchestrator --commit))

      assert exit != 0
      assert output =~ "approved a\n"
      assert output =~ "b  the person's to decide: it is `autonomy: human-authored`"
      assert output =~ "c  the person's to decide: it is `autonomy: human`"
      assert status(root, "a") =~ "status: approved\n"
      assert status(root, "b") == contained("human-authored")
      assert status(root, "c") == contained("human")
    end

    @tag scenario: "verification/FR-1115/S2"
    test "the person approves it by name", %{tmp_dir: root} do
      autonomies(root)

      assert {:ok, %{approved: ~w(b c), refused: []}} =
               Approve.approve(root, ~w(b c), actor: :person)

      assert status(root, "b") =~ "status: approved\n"
    end
  end

  describe "an approved change" do
    defp approved_fixture(root, files, more) do
      config(root, proposed_contract: "proposed/contract.yaml")
      valid(root, "a", Map.put(files, ".openspec.yaml", "status: approved\n"))
      for id <- more, do: valid(root, id)
      git_init(root)
      commit(root, "fixture")
      git_out(root, ~w(rev-parse HEAD))
    end

    @tag scenario: "verification/FR-1116/S1"
    test "is refused when nothing waits, also with --reapprove, and nothing is written", %{
      tmp_dir: root
    } do
      head = approved_fixture(root, %{}, [])

      for flags <- [[], ["--reapprove"]] do
        assert {output, exit} = approve_task(root, "", ["a", "--commit" | flags])
        assert exit != 0
        assert output =~ "a  is already approved and nothing waits in its proposed folder"
        refute output =~ ~r{^approved a$}m
      end

      assert git_out(root, ~w(rev-parse HEAD)) == head
      assert git_out(root, ~w(status --porcelain)) == ""
    end

    @tag scenario: "verification/FR-1116/S2"
    test "is named while the draft beside it is approved in one commit", %{tmp_dir: root} do
      approved_fixture(root, %{}, ~w(b))

      assert {output, exit} = approve_task(root, "", ~w(a b --commit))
      assert exit != 0
      assert output =~ "approved b\n"
      assert output =~ "a  is already approved"
      assert status(root, "b") == "status: approved\n"
      assert git_out(root, ~w(rev-list --count HEAD)) == "2\n"
    end

    test "with a proposed contract waiting is refused naming --reapprove", %{tmp_dir: root} do
      approved_fixture(root, %{"proposed/contract.yaml" => @proposed}, [])

      assert {output, exit} = approve_task(root, "", ~w(a --commit))
      assert exit != 0
      assert output =~ "a  is approved; only a draft is approved"
      assert output =~ ~r/^fix: .*--reapprove/m
    end
  end

  describe "a contract test written after approval" do
    @contract_dirs [
      proposed_contract: "proposed/contract.yaml",
      proposed_contract_dir: "proposed/contract"
    ]
    @late_contract "scenarios:\n  - id: verification/FR-1008/S1\n    test: contract/b_test.exs\n    app: demo\n"

    defp late_fixture(root, files, status \\ "approved") do
      config(root, @contract_dirs)

      valid(
        root,
        "a",
        Map.merge(
          %{
            ".openspec.yaml" => "status: #{status}\n",
            "contract.yaml" => @late_contract,
            "proposed/contract/b_test.exs" => @a_test
          },
          files
        )
      )

      git_init(root)
      commit(root, "fixture")
    end

    @tag scenario: "verification/FR-1117/S1"
    test "moves under --reapprove, and the contract and the status stay", %{tmp_dir: root} do
      for status <- ~w(approved in-progress) do
        at = Path.join(root, status)
        late_fixture(at, %{}, status)

        assert {output, 0} = approve_task(at, "", ~w(a --reapprove --commit))
        assert output =~ "approved a"
        assert status(at, "a") == "status: #{status}\n"

        assert git_out(at, ~w(show --no-renames --name-status --format= HEAD))
               |> String.split("\n", trim: true)
               |> Enum.sort() == [
                 "A\topenspec/changes/a/contract/b_test.exs",
                 "D\topenspec/changes/a/proposed/contract/b_test.exs"
               ]

        assert git_out(at, ~w(status --porcelain)) == ""
      end
    end

    @tag scenario: "verification/FR-1117/S2"
    test "that no contract names, or that overwrites one, moves nothing", %{tmp_dir: root} do
      for {path, named} <- [
            {"proposed/contract/c_test.exs", "proposed/contract/c_test.exs"},
            {"contract/b_test.exs", "proposed/contract/b_test.exs would overwrite"}
          ] do
        at = Path.join(root, Path.dirname(path))
        late_fixture(at, %{path => "defmodule Other do\nend\n"})
        before = files_of(at)

        assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.late_test"]}} =
                 Approve.approve(at, ~w(a), actor: :person, reapprove: true)

        assert reason =~ named
        assert files_of(at) == before
        assert git_out(at, ~w(status --porcelain)) == ""
      end
    end

    @tag scenario: "verification/FR-12279/S1"
    test "moves nothing when its folder is empty or a file", %{tmp_dir: root} do
      for {name, files, why} <- [
            {"empty", %{}, "has an empty tests folder proposed/contract/"},
            {"file", %{"proposed/contract" => "x"}, "proposed/contract is a file"}
          ] do
        at = Path.join(root, name)
        config(at, @contract_dirs)
        base = %{".openspec.yaml" => "status: in-progress\n", "contract.yaml" => @late_contract}
        valid(at, "a", Map.merge(base, files))
        git_init(at)
        commit(at, "fixture")

        if files == %{},
          do: File.mkdir_p!(Path.join(at, "openspec/changes/a/proposed/contract"))

        assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: [fix]}} =
                 Approve.approve(at, ~w(a), actor: :person, reapprove: true)

        assert reason =~ why
        assert fix == "approve.proposed_contract"
        assert git_out(at, ~w(status --porcelain)) == ""
      end
    end

    @tag scenario: "verification/FR-1117/S3"
    test "is not moved by an agent", %{tmp_dir: root} do
      late_fixture(root, %{})

      assert {output, exit} = approve_task(root, "agent", ~w(a --reapprove))
      assert exit != 0
      assert output =~ "GATEHOUSE_ACTOR is agent"
      assert git_out(root, ~w(status --porcelain)) == ""
    end
  end

  describe "a trailer of the approval commit" do
    @coauthor "Co-Authored-By: A Model <model@example.com>"

    @tag scenario: "verification/FR-12280/S1"
    test "is added after the person's lines", %{tmp_dir: root} do
      fixture(root, ~w(a))
      second = "Co-Authored-By: B <b@example.com>"

      assert {_output, 0} =
               approve_task(root, "", [
                 "a",
                 "--commit",
                 "--trailer",
                 @coauthor,
                 "--trailer",
                 second
               ])

      message = git_out(root, ~w(log -1 --format=%B))
      assert message =~ ~r/^Approved-By: person$/m
      assert message =~ ~r/^Person: .+\n#{Regex.escape(@coauthor)}\n#{Regex.escape(second)}$/m
    end

    @tag scenario: "verification/FR-12280/S2"
    test "with another key, or a second line, refuses the call", %{tmp_dir: root} do
      fixture(root, ~w(a))
      head = git_out(root, ~w(rev-parse HEAD))

      for trailer <- [
            "Approved-By: person",
            "co-authored-by: A <a@example.com>",
            @coauthor <> "\nApproval-Kind: narrowing"
          ] do
        assert {output, exit} = approve_task(root, "", ["a", "--commit", "--trailer", trailer])
        assert exit != 0
        assert output =~ "is not one line `Co-Authored-By: ...`"
      end

      assert git_out(root, ~w(rev-parse HEAD)) == head
      assert status(root, "a") == "status: draft\n"
    end
  end
end
