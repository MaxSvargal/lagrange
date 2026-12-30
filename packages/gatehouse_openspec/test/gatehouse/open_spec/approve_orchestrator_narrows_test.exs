defmodule Gatehouse.OpenSpec.ApproveOrchestratorNarrowsTest do
  # protects: a covered narrowing is signed by whom the product lets, and the readonly step passes it alone (verification/FR-1213, verification/FR-9156, verification/FR-9170)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Approve, Scr}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @dir "openspec/changes/a"
  @on [orchestrator_narrows: [except: []]]
  @proposal "## Why\n\nA person names the work to start, and the reason is long enough to read.\n\n## What Changes\n\n- One thing changes in demo.\n"
  @delta """
  ## ADDED Requirements

  ### Requirement: `fixture-orders/FR-001` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#fixture-orders/FR-001/S1}
  - **WHEN** asked
  - **THEN** it does

  #### Scenario: it does again {#fixture-orders/FR-001/S2}
  - **WHEN** asked again
  - **THEN** it does again
  """
  @s1 "version: 1\nscenarios:\n  - id: fixture-orders/FR-001/S1\n    test: test/a_test.exs\n    app: demo\n"
  @s2 "  - id: fixture-orders/FR-001/S2\n    test: test/b_test.exs\n    app: demo\n"
  @scr """
  # Drop the second scenario

  Decision: accepted by the owner
  Covers: contract.yaml#fixture-orders/FR-001/S2

  ## Blast radius

  contained. Only the contract follows what is built.
  """

  defp fixture(root, settings, files \\ %{}) do
    put(
      root,
      ".gatehouse.exs",
      inspect(
        extensions: [Gatehouse.OpenSpec],
        openspec: [proposed_contract: "proposed/contract.yaml"] ++ settings,
        readonly: ["openspec/changes/*/contract.yaml"]
      )
    )

    change(
      root,
      "a",
      Map.merge(
        %{
          ".openspec.yaml" => "status: in-progress\nblast_radius: contained\n",
          "proposal.md" => @proposal,
          "specs/fixture-orders/spec.md" => @delta,
          "contract.yaml" => @s1 <> @s2,
          "proposed/contract.yaml" => @s1,
          "scr/drop.md" => @scr
        },
        files
      )
    )

    git_init(root)
    commit(root, "fixture")
    git(root, ~w(checkout -q -b work))
  end

  defp narrow(root, opts \\ []) do
    Approve.approve(
      root,
      ["a"],
      Keyword.merge([by: :orchestrator, actor: :person, narrow: true, reapprove: true], opts)
    )
  end

  defp kept(result) do
    assert {:ok, %{approved: [], refused: [{"a", why}], fixes: ["approve.narrow_actor"]}} = result
    why
  end

  defp out(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  @tag scenario: "verification/FR-1213/S4"
  test "with the setting the orchestrator signs a covered narrowing, and readonly passes it",
       %{tmp_dir: root} do
    fixture(root, @on)

    assert {:ok, %{approved: ["a"], refused: [], commit: sha}} = narrow(root, commit: true)
    assert is_binary(sha)
    refute File.read!(Path.join(root, "#{@dir}/contract.yaml")) =~ "FR-001/S2"

    message = out(root, ~w(log -1 --format=%B))
    assert message =~ "Approval-Kind: narrowing\n"
    assert message =~ "Amends: a\n"
    assert message =~ "Approved-By: orchestrator\n"

    assert Gatehouse.Readonly.run(root, base: "main", actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1213/S4"
  test "the setting opens it to a main session alone, covered by an SCR", %{tmp_dir: root} do
    fixture(root, @on, %{"scr/drop.md" => String.replace(@scr, "Decision: accepted", "Asked")})
    assert {:ok, %{approved: [], fixes: ["approve.narrow_scr"]}} = narrow(root)

    for actor <- [:agent, :runner], do: assert(kept(narrow(root, actor: actor)) =~ "#{actor}")
    assert kept(narrow(root, by: {:rule, "x"})) =~ "person's decision"
  end

  @tag scenario: "verification/FR-1213/S5"
  test "what the person kept is refused with its reason, and nothing is written", %{
    tmp_dir: tmp
  } do
    guarded = String.replace(@delta, "ADDED", "MODIFIED")

    for {{settings, files, reason}, n} <-
          Enum.with_index([
            {[deep_capabilities: ["fixture-orders"]], %{},
             "touches fixture-orders, which `deep_capabilities:`"},
            {[orchestrator_narrows: [except: [:"fixture-orders"]]], %{},
             "touches fixture-orders, which `orch"},
            {[orchestrator_narrows: [except: ["demo"]]], %{}, "touches demo, which `orch"},
            {[], %{".openspec.yaml" => "status: in-progress\nblast_radius: critical\n"},
             "is `blast_radius: critical`"},
            {[], %{".openspec.yaml" => "status: in-progress\n"}, "states no `blast_radius:`"},
            {[],
             %{
               ".openspec.yaml" =>
                 "status: in-progress\nblast_radius: contained\nautonomy: human\n"
             }, "is `autonomy: human`"},
            {[], %{"scr/drop.md" => String.replace(@scr, "contained.", "critical.")},
             "narrows by scr/drop.md, whose blast radius is critical"},
            {[], %{"scr/drop.md" => String.replace(@scr, "contained.", "Small.")},
             "narrows by scr/drop.md, which states no one blast radius"},
            {[], %{"scr/drop.md" => @scr <> "The tenant_id filter goes.\n"},
             "names the tenant field tenant_id"},
            {[],
             %{
               "specs/fixture-orders/spec.md" => guarded,
               "../../guards.txt" => "fixture-orders/FR-001\n",
               "../../specs/fixture-orders/spec.md" =>
                 "# fixture-orders\n\n## Purpose\n\nOrders ship, and this purpose is long enough to pass the strict check.\n\n## Requirements\n\n" <>
                   String.replace(@delta, "## ADDED Requirements\n\n", "")
             }, "modifies the guards fixture-orders/FR-001"}
          ]) do
      root = Path.join(tmp, "#{n}")
      fixture(root, Keyword.merge(@on, settings), files)

      assert kept(narrow(root, commit: true)) =~ reason
      assert out(root, ~w(status --porcelain)) == ""
      assert out(root, ~w(log --format=%s)) == "fixture\n"
      assert {:ok, %{approved: ["a"]}} = narrow(root, by: :person)
    end
  end

  @tag scenario: "verification/FR-1213/S6"
  test "a rehearsal by any actor answers as the run by that signer would", %{tmp_dir: tmp} do
    for {settings, approved} <- [{[], []}, {@on, ["a"]}, {[except: ["demo"]], []}] do
      root = Path.join(tmp, "#{System.unique_integer([:positive])}")

      settings =
        if settings[:except], do: [orchestrator_narrows: settings], else: settings

      fixture(root, settings)
      before = out(root, ~w(for-each-ref))

      assert {:ok, %{approved: ^approved, commit: nil}} = narrow(root, check: true, actor: :agent)
      assert out(root, ~w(status --porcelain)) == ""
      assert out(root, ~w(for-each-ref)) == before
      assert {:ok, %{approved: ^approved}} = narrow(root)
    end
  end

  # The files of a second change `b` beside the `a` of `fixture/3`, with the ids of FR-002.
  defp second(files \\ %{}) do
    all = %{
      ".openspec.yaml" => "status: in-progress\nblast_radius: contained\n",
      "proposal.md" => @proposal,
      "specs/fixture-orders/spec.md" => @delta,
      "contract.yaml" => @s1 <> @s2,
      "proposed/contract.yaml" => @s1,
      "scr/drop.md" => @scr
    }

    for {file, text} <- Map.merge(all, files),
        into: %{},
        do: {"../b/" <> file, String.replace(text, "FR-001", "FR-002")}
  end

  defp both(root, opts) do
    Approve.approve(root, ~w(a b), [actor: :person, narrow: true, reapprove: true] ++ opts)
  end

  defp one_more_line(root) do
    contract = Path.join(root, "#{@dir}/contract.yaml")
    File.write!(contract, File.read!(contract) <> "\n")
    git(root, ~w(add -A))
  end

  describe "the readonly step over a staged narrowing" do
    defp judged(root, actor, signer) do
      Gatehouse.Config.with_scoped(
        :env,
        %{"GATEHOUSE_ACTOR" => actor, "GATEHOUSE_NARROWED_BY" => signer},
        fn -> Gatehouse.Readonly.run(root, base: "main") end
      )
    end

    @tag scenario: "verification/FR-9170/S4"
    test "passes for its signer, and for no agent or runner", %{tmp_dir: tmp} do
      for {settings, by} <- [{[], :person}, {@on, :orchestrator}] do
        root = Path.join(tmp, "#{by}")
        fixture(root, settings)
        assert {:ok, %{approved: ["a"]}} = narrow(root, by: by)
        git(root, ~w(add -A))

        assert judged(root, nil, "#{by}") == :ok
        assert {:warned, _} = judged(root, nil, nil)

        for actor <- ~w(agent runner) do
          assert {_outcome, text} = judged(root, actor, "#{by}")
          assert text =~ "#{@dir}/contract.yaml: modified"
        end
      end
    end

    @tag scenario: "verification/FR-9170/S5"
    test "stays refused over one more line, or a signer the product does not let", %{
      tmp_dir: root
    } do
      fixture(root, [])
      assert {:ok, %{approved: ["a"]}} = narrow(root, by: :person)
      git(root, ~w(add -A))
      assert {:warned, _} = judged(root, nil, "orchestrator")

      one_more_line(root)
      assert {:warned, text} = judged(root, nil, "person")
      assert text =~ "#{@dir}/contract.yaml: modified"
    end

    @tag scenario: "verification/FR-9170/S4"
    test "is named to the hooks of the narrowing's own commit alone", %{tmp_dir: root} do
      wider = %{"contract.yaml" => @s1, "proposed/contract.yaml" => @s1 <> @s2}
      fixture(root, [], second(wider))
      hook = Path.join(root, ".git/hooks/pre-commit")
      File.mkdir_p!(Path.dirname(hook))
      File.write!(hook, "#!/bin/sh\necho \"[$GATEHOUSE_NARROWED_BY]\" >> .git/named\n")
      File.chmod!(hook, 0o755)

      assert {:ok, %{approved: ["a"]}} = narrow(root, by: :person, commit: true)

      assert {:ok, %{approved: ["b"]}} =
               Approve.approve(root, ["b"], actor: :person, reapprove: true, commit: true)

      assert File.read!(Path.join(root, ".git/named")) == "[person]\n[]\n"
    end
  end

  @tag scenario: "verification/FR-9156/S5"
  test "the readonly step passes a person's committed narrowing, and not with one more line",
       %{tmp_dir: root} do
    fixture(root, [])
    assert {:ok, %{approved: ["a"]}} = narrow(root, by: :person, commit: true)
    assert Gatehouse.Readonly.run(root, base: "main", actor: :agent) == :ok

    one_more_line(root)
    git(root, ~w(commit -q --amend --no-edit))

    assert {:error, text} = Gatehouse.Readonly.run(root, base: "main", actor: :agent)
    assert text =~ "#{@dir}/contract.yaml: modified"
  end

  @tag scenario: "verification/FR-1213/S7"
  test "several narrowings are one commit that names each, and readonly passes it", %{
    tmp_dir: tmp
  } do
    for {settings, by} <- [{[], :person}, {@on, :orchestrator}] do
      root = Path.join(tmp, "#{by}")
      fixture(root, settings, second())
      assert {:ok, %{approved: ["a", "b"], refused: []}} = both(root, by: by, commit: true)

      assert out(root, ~w(log --format=%s)) == "Approve a, b\nfixture\n"
      message = out(root, ~w(log -1 --format=%B))
      assert message =~ "Approval-Kind: narrowing\nAmends: a\nAmends: b\n"
      assert message =~ "Approved-By: #{by}\n"

      for id <- ~w(a b),
          do: refute(File.read!(Path.join(root, "openspec/changes/#{id}/contract.yaml")) =~ "/S2")

      assert Gatehouse.Readonly.run(root, base: "main", actor: :agent) == :ok
    end
  end

  @tag scenario: "verification/FR-1213/S8"
  test "one refused narrowing refuses the whole call, and nothing is written", %{tmp_dir: tmp} do
    critical = "status: in-progress\nblast_radius: critical\n"

    for {by, files, key} <- [
          {:person, %{"scr/drop.md" => "Asked\n"}, "approve.narrow_scr"},
          {:orchestrator, %{".openspec.yaml" => critical}, "approve.narrow_actor"}
        ],
        mode <- [[], [commit: true], [check: true]] do
      root = Path.join(tmp, "#{by}#{System.unique_integer([:positive])}")
      fixture(root, @on, second(files))

      assert {:ok, %{approved: [], commit: nil, refused: refused, fixes: fixes}} =
               both(root, [by: by] ++ mode)

      assert [{"a", "refused with b"}, {"b", _why}] = Enum.sort(refused)
      assert Enum.sort(fixes) == Enum.sort(["approve.narrow_together", key])
      assert out(root, ~w(status --porcelain)) == ""
      assert out(root, ~w(log --format=%s)) == "fixture\n"
    end
  end

  test "a radius is the one word a heading's first line starts with" do
    assert Scr.radius("## Downstream\n\n- all\n\n## Radius\n\n`Coupled`: two apps\n") == "coupled"
    assert Scr.radius("## Blast radius\n\ncontained | coupled | critical\n") == nil
    assert Scr.radius("## Blast radius\n\ncontained\n\n## Later\n\ncritical\n") == nil
    assert Scr.radius("The blast radius is contained.\n") == nil
  end

  test "a setting of another shape is refused" do
    for value <- [true, [only: ["a"]], [except: "a"], [except: [nil]]] do
      assert_raise ArgumentError, ~r/orchestrator_narrows/, fn ->
        Gatehouse.OpenSpec.validate(orchestrator_narrows: value)
      end
    end
  end
end
