defmodule Gatehouse.OpenSpec.ConsumersTest do
  # protects: verification/FR-058
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Consumers

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @costed """
  ## Consumers

  - Builder: `apps/builder/mix.exs`
  - Shop: the render flow

  Cost: one module and one behaviour.
  Escape hatch: a product calls the adapter directly.
  """

  defp draft(root, id, level, proposal, files \\ %{}) do
    yaml = "status: draft\n" <> if(level, do: "level: #{level}\n", else: "")
    change(root, id, Map.put(files, "proposal.md", "## Why\n\nA reason.\n\n" <> proposal))
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
  end

  defp failed(root) do
    for finding <- Consumers.findings(root), not finding.advisory, do: finding.message
  end

  defp named?(messages, id), do: Enum.any?(messages, &String.starts_with?(&1, id <> ":"))

  @tag scenario: "verification/FR-058/S1"
  test "a platform draft without the section and a draft without a level fail",
       %{tmp_dir: root} do
    draft(root, "add-a-platform-thing", "platform", "## What Changes\n\n- a thing\n")
    draft(root, "add-an-unlevelled-thing", nil, "## What Changes\n\n- a thing\n")
    draft(root, "add-a-product-thing", "product", "## What Changes\n\n- a thing\n")

    messages = failed(root)
    assert named?(messages, "add-a-platform-thing")
    assert named?(messages, "add-an-unlevelled-thing")
    refute named?(messages, "add-a-product-thing")
    assert {:failed, _} = Gatehouse.Gates.run_check(Consumers, root)
  end

  @tag scenario: "verification/FR-058/S2"
  test "one consumer, a first consumer that does not exist, or no escape hatch fails",
       %{tmp_dir: root} do
    put(root, "apps/builder/mix.exs", "")

    draft(root, "one-consumer", "platform", """
    ## Consumers

    - Builder: `apps/builder/mix.exs`

    Cost: small.
    Escape hatch: call the adapter.
    """)

    draft(root, "imagined-consumer", "platform", """
    ## Consumers

    - Builder: `apps/nowhere/lib/imagined.ex`
    - Shop: the render flow

    Cost: small.
    Escape hatch: call the adapter.
    """)

    draft(root, "no-escape", "platform", String.replace(@costed, ~r/^Escape hatch:.*\n/m, ""))
    draft(root, "costed-consumers", "platform", @costed)

    messages = failed(root)
    assert named?(messages, "one-consumer")
    assert named?(messages, "imagined-consumer")
    assert named?(messages, "no-escape")
    refute named?(messages, "costed-consumers")
  end

  @tag scenario: "verification/FR-058/S5"
  test "one consumer passes with a Generic line and fails with an empty one", %{tmp_dir: root} do
    put(root, "apps/builder/mix.exs", "")

    draft(root, "generic-capability", "platform", """
    ## Consumers

    - Builder: `apps/builder/mix.exs`

    Generic: a shop would take orders through it unchanged; it names no builder concept.
    Cost: one behaviour.
    Escape hatch: call the adapter.
    """)

    draft(root, "empty-generic", "platform", """
    ## Consumers

    - Builder: `apps/builder/mix.exs`

    Generic:
    Cost: one behaviour.
    Escape hatch: call the adapter.
    """)

    draft(root, "only-generic", "platform", """
    ## Consumers

    Generic: anything.
    Cost: one behaviour.
    Escape hatch: call the adapter.
    """)

    messages = failed(root)
    refute named?(messages, "generic-capability")
    assert named?(messages, "empty-generic")
    assert named?(messages, "only-generic")
  end

  @tag scenario: "verification/FR-058/S3"
  test "incubating stays out of packages and approved changes are not read", %{tmp_dir: root} do
    draft(root, "incubating-in-product", "platform", "## Consumers\n\none (incubating)\n")
    change(root, "approved-old", %{"proposal.md" => "## What Changes\n\n- x\n"})
    put(root, "openspec/changes/approved-old/.openspec.yaml", "status: approved\n")

    draft(
      root,
      "incubating-in-package",
      "platform",
      "## Consumers\n\none (incubating)\n",
      %{"tasks.md" => "- [ ] 1.1 Add `packages/lagrange_engine/lib/lagrange/engine/x.ex`.\n"}
    )

    messages = failed(root)
    assert named?(messages, "incubating-in-package")
    refute named?(messages, "incubating-in-product")
    refute named?(messages, "approved-old")
  end

  @tag scenario: "verification/FR-058/S4"
  test "a consumer root that is not checked out leaves the path unchecked", %{tmp_dir: root} do
    config(root, consumer_roots: ["../shop"])

    draft(root, "shop-consumer", "platform", """
    ## Consumers

    - Shop: `apps/shop/lib/shop.ex`
    - Builder: the render flow

    Cost: small.
    Escape hatch: call the adapter.
    """)

    assert failed(root) == []
    assert [%{advisory: true, message: message}] = Consumers.findings(root)
    assert message =~ "shop-consumer: not checked: ../shop;"
    assert message =~ "apps/shop/lib/shop.ex"
    assert {:ok, _} = Gatehouse.Gates.run_check(Consumers, root)
  end

  test "a path under a consumer root that is on disk passes", %{tmp_dir: root} do
    shop = Path.join(root, "shop")
    project = Path.join(root, "platform")
    put(shop, "apps/shop/lib/shop.ex", "")
    config(project, consumer_roots: ["../shop"])

    draft(project, "shop-consumer", "platform", """
    ## Consumers

    - Shop: `apps/shop/lib/shop.ex:3`
    - Builder: the render flow

    Cost: small.
    Escape hatch: call the adapter.
    """)

    assert Consumers.findings(project) == []
  end

  @tag subject: "Gatehouse.OpenSpec.Consumers/a-lane-resolves-roots-from-the-main-checkout"
  test "a linked worktree elsewhere resolves a relative root as its main checkout does",
       %{tmp_dir: tmp} do
    main = Path.join(tmp, "platform")
    lane = Path.join(tmp, "lanes/one")
    put(tmp, "shop/apps/shop/lib/shop.ex", "")
    config(main, consumer_roots: ["../shop"])
    git_init(main)
    commit(main, "settings")
    git(main, ["worktree", "add", "-q", "-b", "one", lane])

    shop_draft = fn path ->
      draft(lane, "shop-consumer", "platform", """
      ## Consumers

      - Shop: `#{path}`
      - Builder: the render flow

      Cost: small.
      Escape hatch: call the adapter.
      """)
    end

    # `../shop` from the lane is `lanes/shop`, which is not on disk; from
    # the main checkout it is `shop`, which is.
    shop_draft.("apps/shop/lib/shop.ex")
    assert Consumers.findings(lane) == []

    shop_draft.("apps/shop/lib/gone.ex")

    assert [%{advisory: false, message: "shop-consumer: the first consumer names" <> _}] =
             Consumers.findings(lane)
  end
end
