defmodule Lagrange.Loop.StewardDraftRuleTest do
  # protects: coding-loop/FR-593 each open draft is a trigger of the
  # steward's pass, a new one after an edit, never a stream row.
  # protects: coding-loop/FR-594 a fixed rule approves a process draft or
  # sends it to the orchestrator with the test that failed.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Steward.{Digest, HostActions}
  alias Lagrange.Loop.Verdicts

  @entry [id: "approve-tooling", action: :approve, repo: "product", trigger: [row: "draft"]]

  # Strict validation fails for a change named `v` only.
  @validate ~s([ "$0" != v ] || { echo '✗ v: no scenario'; exit 1; })
  @openspec "[validate: [\"sh\", \"-c\", #{inspect(@validate)}]]"

  defp design(questions \\ "None."),
    do: "## Context\n\nA fixture.\n\n## Open Questions\n\n#{questions}\n"

  defp proposal(why),
    do: "## Why\n\n#{why}\n\n## What Changes\n\n- #{why}\n"

  defp draft(why, opts \\ []) do
    %{
      tasks: "## 1. Work\n\n- [ ] 1.1 Do it {tokens: 1000}\n",
      design: Keyword.get(opts, :design, design()),
      radius: "contained",
      meta:
        "status: #{Keyword.get(opts, :status, "draft")}\nlevel: #{opts[:level] || "process"}\n",
      why: why,
      spec: opts[:spec]
    }
  end

  # A steward fixture whose repository `product` holds `changes`, each a
  # `draft/2` map, with its proposal's Why.
  defp setup_drafts(dir, changes) do
    files =
      for {name, change} <- changes,
          into: %{},
          do: {"openspec/changes/#{name}/proposal.md", proposal(change.why)}

    root = repo!(dir, changes, openspec: @openspec, files: files)

    %{
      root: root,
      stream: Path.join(dir, "verdicts/stream.jsonl"),
      policy: Path.join(dir, "steward.exs"),
      log: Path.join(dir, "steward/decisions.tsv"),
      state: Path.join(dir, "steward/state.json")
    }
  end

  defp two(dir) do
    setup_drafts(dir, %{
      "d" => draft("The gate log rotates nightly so the disk keeps room."),
      "a" => draft("Invoices print a footer with the page count.", status: "approved")
    })
  end

  defp approved_ids do
    Stream.repeatedly(fn ->
      receive do
        {:steward, :approve, id} -> id
      after
        0 -> nil
      end
    end)
    |> Enum.take_while(& &1)
  end

  @tag scenario: "coding-loop/FR-593/S1"
  test "one row per draft, a new one after an edit", %{dir: dir} do
    ctx = dir |> two() |> policy!([@entry])

    pass(ctx)
    assert ["draft:d:" <> first] = approved_ids()

    pass(ctx)
    assert approved_ids() == []

    write!(ctx.root, "openspec/changes/d/tasks.md", "## 1. Work\n\n- [ ] 1.1 Do more\n")
    pass(ctx)
    assert ["draft:d:" <> second] = approved_ids()
    assert second != first
  end

  @tag scenario: "coding-loop/FR-593/S2"
  test "the stream is not written", %{dir: dir} do
    ctx = dir |> two() |> policy!([@entry])

    pass(ctx)

    refute Enum.any?(Verdicts.read(ctx.stream), &(&1["row"] == "draft"))
  end

  defp digest(ctx), do: Digest.entries(ctx.root, DateTime.utc_now())

  @tag scenario: "coding-loop/FR-594/S1"
  test "a process draft that passes is approved", %{dir: dir} do
    ctx =
      dir
      |> setup_drafts(%{"t" => draft("The gate log rotates nightly so the disk keeps room.")})
      |> policy!([@entry])

    assert [{"approve-tooling|draft:t:" <> _, "approved in " <> sha}] =
             pass(ctx, actions: HostActions)

    message = git!(ctx.root, ["log", "-1", "--format=%B", sha])
    assert message =~ "Acted-By: steward"
    assert message =~ "Approval-Rule: tooling-draft"
    assert length(Regex.scan(~r/^Approval-Rule:/m, message)) == 1
    assert meta(ctx.root, "t") =~ "status: approved"
    assert digest(ctx) == []
  end

  @tag scenario: "coding-loop/FR-594/S2"
  test "each failing test is named", %{dir: dir} do
    heading = "### Requirement: `fixture-x/FR-1` - the nightly invoice export runs at two\n"

    ctx =
      dir
      |> setup_drafts(%{
        "p" => draft("Workers restart their pool after a crash.", level: "platform"),
        "q" => draft("Badges show a colour per status.", design: design("- Which colour?")),
        "r" =>
          draft("The nightly invoice export runs at two and mails the totals.",
            spec: "## ADDED Requirements\n\n" <> heading
          ),
        "o" =>
          draft("The nightly invoice export runs at two and mails the totals.",
            status: "approved",
            spec: "## ADDED Requirements\n\n" <> String.replace(heading, "FR-1", "FR-2")
          )
      })
      |> policy!([@entry])

    pass(ctx)
    pass(ctx)

    refute_received {:steward, :approve, _}

    texts = Map.new(digest(ctx), &{&1["trigger"], &1["text"]})
    assert map_size(texts) == 3
    assert [p] = for({"draft:p:" <> _, text} <- texts, do: text)
    assert [q] = for({"draft:q:" <> _, text} <- texts, do: text)
    assert [r] = for({"draft:r:" <> _, text} <- texts, do: text)
    assert p =~ "the test level"
    assert q =~ "the test questions"
    assert r =~ "the test duplicate" and r =~ "duplicates o"
  end

  @tag scenario: "coding-loop/FR-594/S3"
  test "a refused check carries Approve's reason", %{dir: dir} do
    ctx =
      dir
      |> setup_drafts(%{"v" => draft("Lane logs keep their last hundred lines.")})
      |> policy!([@entry])

    pass(ctx)
    pass(ctx)

    refute_received {:steward, :approve, _}
    assert [%{"kind" => "approve rule", "text" => text}] = digest(ctx)
    assert text =~ "the test check"
    assert text =~ "openspec validate --strict"
  end

  test "a questions section that carries a note for the person is open", %{dir: dir} do
    note = "None blocking. Noted for the person: the ratio is a start value."

    ctx =
      dir
      |> setup_drafts(%{
        "n" => draft("Lane logs keep their last hundred lines.", design: design(note))
      })
      |> policy!([@entry])

    pass(ctx)

    refute_received {:steward, :approve, _}
    assert [%{"text" => text}] = digest(ctx)
    assert text =~ "the test questions"
  end

  test "the policy refuses a duplicate_ratio that is not a positive number", %{dir: dir} do
    ctx = dir |> two() |> policy!([Keyword.put(@entry, :limits, duplicate_ratio: "high")])

    assert [{"policy", {:error, reason}}] = pass(ctx)
    assert reason =~ "duplicate_ratio"
  end
end
