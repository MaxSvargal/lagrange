defmodule Lagrange.Loop.StewardDraftRuleTest do
  # protects: coding-loop/FR-593 each open draft is a trigger of the
  # steward's pass, a new one after an edit, never a stream row.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Verdicts

  @entry [id: "approve-tooling", action: :approve, repo: "product", trigger: [row: "draft"]]

  # Strict validation fails for a change named `v` only.
  @openspec ~s([validate: ["sh", "-c", "[ \\"$0\\" != v ] || { echo '✗ v: no scenario'; exit 1; }"]])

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
      why: why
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
end
