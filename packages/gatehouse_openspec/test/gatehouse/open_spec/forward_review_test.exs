defmodule Gatehouse.OpenSpec.ForwardReviewTest do
  # protects: verification/FR-1304
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Approve, ForwardReview}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @template """
  ## Forward review

  ### Options

  <!-- Open with a door -->

  ### Recursion and re-entry

  <!-- What it does when it calls itself -->

  ### Security and tenancy

  <!-- Secrets and tenants -->

  ### Grounding

  <!-- Optional: sources -->
  """

  setup %{tmp_dir: root} do
    put(root, "openspec/schemas/lagrange/templates/design.md", "## Context\n\n" <> @template)
    :ok
  end

  defp design(root, id, overrides \\ %{}, created \\ "2026-11-20") do
    answers =
      Map.merge(
        %{
          "Options" => "Two-way door: one template line",
          "Recursion and re-entry" => "n/a: reads files only",
          "Security and tenancy" => "n/a: tracked files only"
        },
        overrides
      )

    body =
      "## Context\n\nx\n\n## Forward review\n\n" <>
        Enum.map_join(answers, fn {h, a} -> if a, do: "### #{h}\n\n#{a}\n\n", else: "" end)

    change(root, id, %{"design.md" => body})

    put(
      root,
      "openspec/changes/#{id}/.openspec.yaml",
      "schema: lagrange\nstatus: draft\ncreated: #{created}\n"
    )
  end

  defp failed(root),
    do: Enum.map(ForwardReview.findings(root, since: ~D[2026-11-12]), & &1.message)

  @tag scenario: "verification/FR-1304/S1"
  test "a missing heading fails naming the change and the heading", %{tmp_dir: root} do
    design(root, "no-recursion", %{"Recursion and re-entry" => nil})
    design(root, "all-there")

    assert [message] = failed(root)
    assert message =~ "no-recursion"
    assert message =~ "`Recursion and re-entry` is missing"
    # Fault-injection sibling: a body that is only the template's prompt is empty too.
    design(root, "prompt-only", %{"Security and tenancy" => "<!-- Secrets and tenants -->"})

    assert Enum.any?(
             failed(root),
             &(&1 =~ "prompt-only" and &1 =~ "Security and tenancy` is empty")
           )
  end

  @tag scenario: "verification/FR-1304/S2"
  test "an n/a with no reason fails, one with a reason passes", %{tmp_dir: root} do
    design(root, "bare-na", %{"Security and tenancy" => "n/a:"})
    design(root, "reasoned-na", %{"Security and tenancy" => "n/a: reads only tracked files"})

    assert [message] = failed(root)
    assert message =~ "bare-na" and message =~ "Security and tenancy"
  end

  @tag scenario: "verification/FR-1304/S3"
  test "an older change is not read", %{tmp_dir: root} do
    design(root, "old", %{"Recursion and re-entry" => nil}, "2026-11-11")

    assert failed(root) == []
  end

  @tag scenario: "verification/FR-1304/S4"
  test "the optional heading may be left out", %{tmp_dir: root} do
    design(root, "no-grounding")

    assert failed(root) == []
  end

  @tag scenario: "verification/FR-1304/S5"
  test "the Options heading opens with its door", %{tmp_dir: root} do
    design(root, "door-ok", %{
      "Options" => "Two-way door: one template line, reverted by one commit"
    })

    design(root, "door-missing", %{"Options" => "We weighed three options"})

    assert [message] = failed(root)
    assert message =~ "door-missing" and message =~ "Options"
  end

  test "a schema without the section, or a change without a schema, is reported not checked", %{
    tmp_dir: root
  } do
    put(root, "openspec/schemas/shop/templates/design.md", "## Context\n")

    for id <- ["shop-a", "shop-b"] do
      change(root, id, %{"design.md" => "x"})
      put(root, "openspec/changes/#{id}/.openspec.yaml", "schema: shop\ncreated: 2026-11-20\n")
    end

    change(root, "bare", %{"design.md" => "x"})
    put(root, "openspec/changes/bare/.openspec.yaml", "created: 2026-11-20\n")

    findings = ForwardReview.findings(root, since: ~D[2026-11-12])

    assert Enum.map(findings, & &1.message) |> Enum.sort() ==
             ["not checked: bare (no schema)", "not checked: shop"]

    assert Enum.all?(findings, & &1.advisory)
    assert {:ok, _} = Gatehouse.Gates.run_check(ForwardReview, root)
  end

  test "a schema with no design template is not reported", %{tmp_dir: root} do
    put(root, "openspec/schemas/lean/templates/proposal.md", "## Why\n")
    change(root, "lean-a", %{"design.md" => "x"})
    put(root, "openspec/changes/lean-a/.openspec.yaml", "schema: lean\ncreated: 2026-11-20\n")

    assert ForwardReview.findings(root, since: ~D[2026-11-12]) == []
  end

  test "a change with tasks and no design fails; a schema with no section passes", %{
    tmp_dir: root
  } do
    change(root, "tasks-only", %{"tasks.md" => "- [ ] 1.1 x\n"})

    put(
      root,
      "openspec/changes/tasks-only/.openspec.yaml",
      "schema: lagrange\ncreated: 2026-11-20\n"
    )

    change(root, "own-schema", %{"design.md" => "x"})
    put(root, "openspec/changes/own-schema/.openspec.yaml", "schema: shop\ncreated: 2026-11-20\n")

    assert failed(root) |> Enum.count(&(&1 =~ "tasks-only")) == 3
    refute Enum.any?(failed(root), &(&1 =~ "own-schema"))
  end

  @tag scenario: "verification/FR-1304/S1"
  test "approve refuses a change whose design lacks the forward review", %{tmp_dir: root} do
    config(root, [])

    put(
      root,
      "openspec/changes/archive/2026-11-12-answer-forward-questions-before-approval/specs/v/spec.md",
      "x"
    )

    for {id, files} <- [{"no-design", %{}}, {"with-design", %{"design.md" => design_body()}}] do
      change(root, id, Map.merge(%{"tasks.md" => "- [ ] 1.1 x\n"}, files))

      put(
        root,
        "openspec/changes/#{id}/.openspec.yaml",
        "schema: lagrange\nstatus: draft\ncreated: 2026-11-20\nskip_specs: true\n"
      )
    end

    git_init(root)
    commit(root, "fixture")

    assert {:ok, %{refused: refused, fixes: fixes}} =
             Approve.approve(root, ["no-design", "with-design"], actor: :person, check: true)

    assert [{"no-design", reason}] = refused

    for heading <- ["Options", "Recursion and re-entry", "Security and tenancy"],
        do: assert(reason =~ "Forward review `#{heading}` is missing")

    assert "approve.forward_review" in fixes
  end

  defp design_body,
    do:
      "## Forward review\n\n### Options\n\nTwo-way door: x\n\n" <>
        "### Recursion and re-entry\n\nn/a: x\n\n### Security and tenancy\n\nn/a: x\n"
end
