defmodule Lagrange.Loop.StewardPolicyTest do
  # protects: coding-loop/FR-365 the steward acts only on what its policy
  # file allows, checks a converge's changed roles before it converges,
  # allows nothing when the file does not parse, and writes a start and a
  # result row for every action it takes.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.{Inbox, Verdicts}
  alias Lagrange.Loop.Steward.{Digest, Policy}

  @land [
    id: "land-product",
    action: :land,
    repo: "product",
    trigger: [row: "verdict", gate: "prepush", status: "green"]
  ]

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  @tag scenario: "coding-loop/FR-365/S1"
  test "an allowed land runs the land command once with a start and a result row", ctx do
    policy!(ctx, [@land])
    id = green_batch!(ctx, "prepush:batch1:r1", ["lane/a"])

    assert [{"land-product|" <> ^id, "land done"}] = pass(ctx)
    assert_received {:steward, :land, ^id}

    assert pass(ctx) == []
    refute_received {:steward, :land, _}

    assert [start, result] = log_rows(ctx.log)
    assert start["what"] =~ "start land"
    assert result["what"] =~ "result land" and result["what"] =~ "land done"

    for row <- [start, result] do
      assert row["why"] == "trigger #{id}; policy entry land-product"
      assert row["evidence"] =~ "Acted-By: steward"
      assert row["repo"] == "product"
    end

    assert ["start", "result"] =
             for(r <- Verdicts.read(ctx.stream), r["row"] == "steward", do: r["phase"])
  end

  test "a row no entry names, or an entry of another repository, is left alone", ctx do
    policy!(ctx, [Keyword.put(@land, :repo, "other")])
    green_batch!(ctx, "prepush:batch1:r1", ["lane/a"])

    row!(ctx, %{
      "row" => "verdict",
      "id" => "prepush:x:r2",
      "gate" => "prepush",
      "status" => "red"
    })

    assert pass(ctx) == []
    refute_received {:steward, _, _}
    assert log_rows(ctx.log) == []
  end

  @tag scenario: "coding-loop/FR-365/S2"
  test "a converge whose check also changes the firewall role is escalated, not run", ctx do
    policy!(ctx, [
      [
        id: "converge-loop-host",
        action: :converge,
        repo: "product",
        trigger: [row: "verdict", gate: "converge"],
        limits: [roles: ["loop_host"]]
      ]
    ])

    id = row!(ctx, %{"row" => "verdict", "id" => "converge:main:r1", "gate" => "converge"})
    diff = "loop_host: lagrange-react.service changed; firewall: nftables.conf changed"

    replies = [
      converge_check: {:ok, %{host: "staging", roles: ["loop_host", "firewall"], diff: diff}}
    ]

    assert [{_, {:escalated, text}}] = pass(ctx, replies: replies)
    assert_received {:steward, :converge_check, ^id}
    refute_received {:steward, :converge, _}
    assert text =~ "firewall"

    assert [%{"kind" => "outside the policy", "text" => listed, "trigger" => ^id}] =
             Digest.entries(ctx.root, DateTime.utc_now())

    assert listed =~ "firewall" and listed =~ diff
    assert log_rows(ctx.log) == []
  end

  test "a converge whose check changes only listed roles converges", ctx do
    policy!(ctx, [
      [
        id: "converge-loop-host",
        action: :converge,
        repo: "product",
        trigger: [row: "verdict", gate: "converge"],
        limits: [roles: ["loop_host"]]
      ]
    ])

    id = row!(ctx, %{"row" => "verdict", "id" => "converge:main:r1", "gate" => "converge"})
    replies = [converge_check: {:ok, %{host: "staging", roles: ["loop_host"], diff: "d"}}]

    assert [{_, "converge done"}] = pass(ctx, replies: replies)
    assert_received {:steward, :converge, ^id}
  end

  @tag scenario: "coding-loop/FR-365/S3"
  test "a policy with a syntax error allows nothing and the digest names the file and the error",
       ctx do
    File.write!(ctx.policy, "[allow: [[id: \"land-product\", action: :land,]\n")
    green_batch!(ctx, "prepush:batch1:r1", ["lane/a"])

    assert [{"policy", {:error, reason}}] = pass(ctx)
    refute_received {:steward, _, _}
    assert log_rows(ctx.log) == []

    assert [%{key: key, addressee: "person", reason: text}] = Inbox.items(ctx.root)
    assert key == Digest.key(DateTime.utc_now())
    assert text =~ ctx.policy and text =~ reason and text =~ "line"

    # The same error on the next pass is not listed twice.
    pass(ctx)
    assert [_] = Digest.entries(ctx.root, DateTime.utc_now())
  end

  test "a missing file, a call, an unknown key or an unknown action reads as an error", ctx do
    assert {:error, "cannot read: " <> _} = Policy.read(Path.join(ctx.root, "none.exs"))

    for {text, why} <- [
          {"[allow: [[id: \"x\", action: :land, repo: \"r\", trigger: [row: System.cmd(\"id\", [])]]]]",
           "not data"},
          {"[allow: [], deny: []]", "unknown key"},
          {"[allow: [[id: \"x\", action: :push, repo: \"r\", trigger: [row: \"v\"]]]]", "action"},
          {"[caps: [turns_per_day: -1]]", "positive"}
        ] do
      File.write!(ctx.policy, text)
      assert {:error, reason} = Policy.read(ctx.policy)
      assert reason =~ why
    end
  end

  test "the shipped example policy reads, and allows only the actions of a known entry" do
    path = Application.app_dir(:lagrange_loop, "priv/steward.example.exs")

    assert {:ok, %{caps: %{turns_per_day: 40}, entries: entries}} = Policy.read(path)
    assert Enum.all?(entries, &(&1.action in ~w(answer rerun land converge deploy approve)a))
    refute Enum.any?(entries, &(&1.action == :approve))
  end
end
