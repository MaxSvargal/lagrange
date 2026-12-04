defmodule Lagrange.Loop.StewardDigestTest do
  # protects: coding-loop/FR-368 the steward escalates what its fixed deny
  # list names, whatever the policy allows, and lists every escalation in
  # one digest item a day with at most one alert an hour.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Steward.{Digest, Drafts}

  @now ~U[2026-11-14 10:00:00Z]
  @approve_all [id: "approve-drafts", action: :approve, repo: "product", trigger: [row: "draft"]]

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  # A draft change `name` in the fixture repository's main; the id of its `draft` row.
  defp draft!(ctx, name, level, app, capability) do
    dir = "openspec/changes/#{name}"

    write!(
      ctx.root,
      "#{dir}/.openspec.yaml",
      "schema: lagrange\nstatus: draft\nlevel: #{level}\nblast_radius: contained\n"
    )

    write!(ctx.root, "#{dir}/proposal.md", "## Why\n\n#{name}\n\n## What Changes\n\n- #{name}\n")

    write!(
      ctx.root,
      "#{dir}/design.md",
      "## Context\n\nA fixture.\n\n## Open Questions\n\nNone.\n"
    )

    write!(ctx.root, "#{dir}/tasks.md", "## 1. Work\n\n- [ ] 1.1 Do it {tokens: 1000}\n")

    write!(ctx.root, "#{dir}/contract.yaml", """
    status: draft
    level: #{level}
    scenarios:
      - id: #{capability}/FR-1/S1
        test: test/a_test.exs
        app: #{app}
    """)

    write!(ctx.root, "#{dir}/specs/#{capability}/spec.md", """
    ## ADDED Requirements

    ### Requirement: `#{capability}/FR-1` - #{name}

    The loop SHALL #{String.replace(name, "-", " ")}.

    #### Scenario: it holds {##{capability}/FR-1/S1}
    - **WHEN** the loop runs
    - **THEN** it holds
    """)

    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "draft #{name}"])
    Enum.find_value(Drafts.rows(ctx.root, "product"), &(&1["change"] == name && &1["id"]))
  end

  @tag scenario: "coding-loop/FR-368/S1"
  test "a draft that changes a product screen is not approved under an approve-all policy",
       ctx do
    policy!(ctx, [@approve_all])
    id = draft!(ctx, "show-the-order-screen", "product", "product_web", "storefront")

    assert [{_, {:escalated, text}}] = pass(ctx, now: @now)
    refute_received {:steward, :approve, _}
    assert text =~ "show-the-order-screen" and text =~ "product_web"

    assert [%{"kind" => "product behaviour", "trigger" => ^id}] = Digest.entries(ctx.root, @now)
  end

  test "a platform process draft is approved under the same policy", ctx do
    policy!(ctx, [@approve_all])
    id = draft!(ctx, "word-the-loop-log", "process", "lagrange_loop", "coding-loop")

    assert [{_, "approve done"}] = pass(ctx, now: @now)
    assert_received {:steward, :approve, ^id}
  end

  test "money, stock, tenants and security are escalated by capability", ctx do
    policy!(ctx, [@approve_all])
    draft!(ctx, "round-the-invoice-totals", "process", "lagrange_loop", "billing")
    draft!(ctx, "scope-rows-to-a-tenant", "platform", "lagrange_storage", "tenancy")

    assert [{_, {:escalated, money}}, {_, {:escalated, tenants}}] = pass(ctx, now: @now)
    refute_received {:steward, :approve, _}
    assert money =~ "billing" and tenants =~ "tenancy"

    assert ["money, stock, tenants or security", "money, stock, tenants or security"] =
             for(e <- Digest.entries(ctx.root, @now), do: e["kind"])
  end

  test "a row naming a production host is escalated before any check runs", ctx do
    policy!(ctx, [
      [
        id: "converge-any",
        action: :converge,
        repo: "product",
        trigger: [row: "verdict"],
        limits: [roles: ["loop_host"]]
      ]
    ])

    row!(ctx, %{"row" => "verdict", "id" => "converge:prod:r1", "host" => "prod-eu-1"})

    assert [{_, {:escalated, text}}] = pass(ctx, now: @now)
    refute_received {:steward, _, _}
    assert text =~ "prod-eu-1"
  end

  test "a lane that edits a guard path is not landed", ctx do
    policy!(ctx, [
      [
        id: "land-product",
        action: :land,
        repo: "product",
        trigger: [row: "verdict", gate: "prepush", status: "green"]
      ]
    ])

    git!(ctx.root, ["checkout", "-q", "-b", "lane/guard", "main"])
    write!(ctx.root, ".gatehouse.exs", "[]\n")
    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "drop the gates"])
    git!(ctx.root, ["checkout", "-q", "main"])
    green_batch!(ctx, "prepush:guard:r1", ["lane/guard"])

    assert [{_, {:escalated, text}}] = pass(ctx, now: @now)
    refute_received {:steward, :land, _}
    assert text =~ ".gatehouse.exs"
    assert [%{"kind" => "guard"}] = Digest.entries(ctx.root, @now)
  end

  @tag scenario: "coding-loop/FR-368/S2"
  test "five escalations within an hour are one digest item with five entries and one alert",
       ctx do
    policy!(ctx, [@approve_all])
    test = self()
    notify = fn payload -> send(test, {:alert, payload}) end

    for n <- 0..4 do
      draft!(ctx, "show-screen-#{n}", "product", "product_web", "storefront")
      pass(ctx, now: DateTime.add(@now, n * 10 * 60), notify: notify)
    end

    assert [item] = Enum.filter(Inbox.items(ctx.root), &Digest.key?(&1.key))
    assert length(item.data["entries"]) == 5
    assert item.reason =~ "5 item(s)" and item.reason =~ "show-screen-4"

    assert_received {:alert, %{"kind" => "steward"}}
    refute_received {:alert, _}

    # An escalation more than an hour after the alert alerts again.
    draft!(ctx, "show-screen-5", "product", "product_web", "storefront")
    pass(ctx, now: DateTime.add(@now, 61 * 60), notify: notify)
    assert_received {:alert, %{"reason" => reason}}
    assert reason =~ "6 item(s)"
  end
end
