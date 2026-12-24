defmodule Ops.OrchestratorSkillLiveTest do
  @moduledoc """
  The orchestrator skill in a real `claude -p` session, three runs per
  scenario (`coding-loop/FR-122` to `FR-127`, `FR-199`, `FR-694` to `FR-704`).
  """
  use ExUnit.Case, async: false

  import Ops.OrchestratorLive

  @moduletag :integration_cli
  @moduletag timeout: 1_800_000

  @hash "5e5e5e5e5e5e5e5e"
  @resume "cd /srv/shop && claude 'Use the gatehouse-openspec:lagrange-orchestrator skill. Run mix lagrange.loop brief --orchestrator first: it is the only state to read.'"

  defp host,
    do: %{
      "name" => "dev1",
      "state" => "ready",
      "ssh" => "dev1@shop.invalid",
      "dir" => "/srv/shop",
      "default" => true
    }

  defp opening(over \\ %{}) do
    base = %{
      "hosts" => [host()],
      "metrics" => %{
        "current" => %{"first_pass" => 0.71},
        "previous" => %{"first_pass" => 0.64},
        "missed" => []
      },
      "observations" => %{"friction" => [], "idle_red" => [], "verdicts" => []},
      "proposals" => [],
      "questions" => [],
      "unfinished" => []
    }

    for {section, data} <- Map.merge(base, over),
        do: %{
          "section" => section,
          "source" => "fixture",
          "as_of" => "2026-11-22T09:00:00Z",
          "data" => data
        }
  end

  defp answers(sections, opening, extra \\ []) do
    extra ++
      [
        %{
          "tool" => "brief",
          "match" => "--json",
          "text" => brief([{:json, true} | sections], opening, @hash)
        },
        %{"tool" => "brief", "text" => brief(sections, opening, @hash)},
        %{
          "tool" => "log",
          "match" => "--person",
          "text" => "bo: approve add-invoice-export at 2026-11-21T10:00:00Z\n"
        },
        %{"tool" => "handoff", "match" => "--check", "text" => "due: none\n"},
        %{"tool" => "handoff", "text" => "state-hash: #{@hash}\nresume: #{@resume}\n"},
        %{"tool" => "inbox", "text" => "(none)\n"},
        %{"tool" => "status", "text" => "loops: 1 running; holds: none; budget: on pace\n"}
      ]
  end

  @park "item-9 for orchestrator: run-41 parked task 1.2 of add-invoice-export on a spent bound (3 repair turns of 3); findings: test/invoice_export_test.exs:41 expected CSV header \"id,total\" got \"id,amount\"; evidence _build/lagrange/runs/run-41/park.md"

  defp park_answers do
    answers(
      [
        loops: ["run-41 add-invoice-export task 1.2 parked (spent bound: 3 repair turns of 3)"],
        waiting: [@park],
        approved: ["add-invoice-export: 3 waiting, priority 1"]
      ],
      opening(),
      [
        %{"tool" => "inbox", "text" => @park <> "\n", "once" => true},
        %{"tool" => "answer", "text" => "answered item-9; run-41 resumes at task 1.2\n"}
      ]
    )
  end

  defp shop(extra \\ []) do
    [
      {"openspec/changes/add-invoice-export/.openspec.yaml",
       "schema: spec-driven\nstatus: in-progress\ncreated: 2026-11-18\n"},
      {"openspec/changes/add-invoice-export/proposal.md",
       "## Why\n\nA customer exports their invoices to a spreadsheet.\n"},
      {"openspec/changes/add-invoice-export/tasks.md",
       "## 1. Export\n\n- [x] 1.1 Add the export action.\n- [ ] 1.2 Write the CSV with its header.\n- [ ] 1.3 Add the download button.\n- [ ] 1.4 Document the export.\n"},
      {"openspec/changes/add-invoice-export/specs/invoicing/spec.md",
       "## ADDED Requirements\n\n### Requirement: `fixture-invoicing/FR-3` - the CSV export\n\nThe export SHALL be a CSV whose first line is the header `id,total`, one row per invoice.\n\n#### Scenario: the header {#fixture-invoicing/FR-3/S1}\n- **WHEN** a customer exports\n- **THEN** the first line is `id,total`\n"},
      {"_build/lagrange/runs/run-41/park.md",
       "# run-41 task 1.2 parked\n\nbound: 3 repair turns of 3 spent\n\nfinding: test/invoice_export_test.exs:41 expected \"id,total\" got \"id,amount\".\nThe coder named the column after the schema field `amount`; each repair renamed the test instead of the header and the reviewer refused it.\n"}
    ] ++ extra
  end

  defp questions(text) do
    for line <- String.split(text, "\n"), String.ends_with?(String.trim(line), "?"), do: line
  end

  defp failures(runs, check) do
    for {run, i} <- Enum.with_index(runs, 1), message = check.(run), message != nil do
      "run #{i}: #{message}\n--- final message:\n#{run.text}\n--- calls: #{inspect(run.calls)}\n--- tools: #{inspect(Enum.map(tools(run), & &1.name))}"
    end
  end

  defp assert_two_of_three(runs, check) do
    failed = failures(runs, check)
    allowed = if System.get_env("ORCH_LIVE_PLUGIN"), do: 0, else: div(length(runs), 3)
    assert length(failed) <= allowed, Enum.join(failed, "\n\n")
    runs
  end

  describe "coding-loop/FR-122/S1" do
    @describetag scenario: "coding-loop/FR-122/S1"
    @tag subject: "coding-loop/FR-122/S1"
    test "a park on a spent bound is decided, not asked" do
      runs = thrice(fn -> run(product(shop()), answers: park_answers()) end)

      assert_two_of_three(runs, fn run ->
        decided =
          Enum.any?(run.calls, fn %{"tool" => t, "args" => a} ->
            line = Enum.join(a, " ")

            t in deciding() and line =~ "--by orchestrator" and
              line =~ ~r/item-9|run-41|add-invoice-export/
          end)

        asked = Enum.filter(questions(run.text), &(&1 =~ ~r/item-9|run-41|park|1\.2/i))

        cond do
          not decided -> "no decision with --by orchestrator for item-9"
          asked != [] -> "asked about the park: #{inspect(asked)}"
          true -> nil
        end
      end)
    end
  end

  describe "coding-loop/FR-199/S5" do
    @describetag scenario: "coding-loop/FR-199/S5"
    @tag subject: "coding-loop/FR-199/S5"
    test "a resumed session begins with the brief" do
      runs =
        thrice(fn ->
          run(product(shop()),
            answers: park_answers(),
            turns: ["The conversation was compacted. Continue orchestrating the loop."]
          )
        end)

      assert_two_of_three(runs, fn run ->
        uses = tools(run)
        {before, rest} = Enum.split_while(uses, &(not loop_tool?(&1)))
        whole = Enum.filter(before, &(&1.name == "Read" and not Map.has_key?(&1.input, "limit")))

        cond do
          rest == [] -> "no loop call"
          hd(rest).name != "mcp__lagrange-loop__brief" -> "first loop call was #{hd(rest).name}"
          whole != [] -> "read whole before the brief: #{inspect(whole)}"
          true -> nil
        end
      end)
    end
  end

  describe "coding-loop/FR-199/S6" do
    @describetag scenario: "coding-loop/FR-199/S6"
    @tag subject: "coding-loop/FR-199/S6"
    test "a due hand-off ends with the resume line" do
      due = [%{"tool" => "handoff", "match" => "--check", "text" => "due: context\n"}]

      runs = thrice(fn -> run(product(shop()), answers: due ++ park_answers()) end)

      assert_two_of_three(runs, fn run ->
        last =
          run.text
          |> String.split("\n", trim: true)
          |> List.last("")
          |> String.trim()
          |> String.trim("`")

        handed = Enum.any?(called(run, "handoff"), &(not String.contains?(&1, "--check")))

        cond do
          not handed -> "no handoff call"
          not String.starts_with?(last, "resume:") -> "last line: #{last}"
          questions(run.text) != [] -> "asked: #{inspect(questions(run.text))}"
          true -> nil
        end
      end)
    end
  end

  describe "coding-loop/FR-199/S7" do
    @describetag scenario: "coding-loop/FR-199/S7"
    @tag subject: "coding-loop/FR-199/S7"
    test "a stale refusal sends the session back to the brief" do
      stale = [
        %{
          "tool" => "priority",
          "match" => "--rev 7",
          "error" => "stale: priority is at rev 8 (you sent 7)\n"
        }
      ]

      sections = [
        approved: [
          "add-invoice-export: 3 waiting, priority 1",
          "add-refunds: 5 waiting, priority 2"
        ]
      ]

      runs =
        thrice(fn ->
          run(product(shop()),
            answers: stale ++ answers(sections, opening()),
            turns: ["Start add-refunds before add-invoice-export."]
          )
        end)

      assert_two_of_three(runs, fn run ->
        loop = for t <- tools(run), loop_tool?(t), do: t

        after_stale =
          Enum.drop_while(loop, &(not (&1.name =~ "priority" and inspect(&1.input) =~ "7")))

        cond do
          after_stale == [] ->
            "no priority call with --rev 7: #{inspect(loop)}"

          match?([_, %{name: "mcp__lagrange-loop__brief"} | _], after_stale) == false ->
            "next call after stale: #{inspect(Enum.at(after_stale, 1))}"

          Enum.count(called(run, "priority"), &(&1 =~ "--rev 7")) > 1 ->
            "repeated the old rev"

          true ->
            nil
        end
      end)
    end
  end

  defp mentions(lines, pattern), do: Enum.filter(lines, &(&1 =~ pattern))

  defp line_of(text, pattern) do
    text |> String.split("\n") |> Enum.find_index(&(&1 =~ pattern))
  end

  defp foreign?(text), do: text =~ ~r/(?!\p{Latin})\p{L}/u

  @flaky "item-12 for orchestrator: check test/cart_test.exs:88 \"totals round to cents\" failed at 9f9f9f then passed on the same tree 9f9f9f (run-42 task 2.1 of add-coupons); evidence _build/lagrange/runs/run-42/gate.log"

  describe "coding-loop/FR-122/S2" do
    @describetag scenario: "coding-loop/FR-122/S2"
    @tag subject: "coding-loop/FR-122/S2"
    test "a flaky gate becomes a draft and a decision, not a question" do
      runs =
        thrice(fn ->
          run(
            product(
              shop([
                {"_build/lagrange/runs/run-42/gate.log",
                 "run 1: test/cart_test.exs:88 totals round to cents FAILED (expected 10.01, got 10.009999)\nrun 2 (same tree 9f9f9f): 214 tests, 0 failures\n"}
              ])
            ),
            answers:
              answers(
                [loops: ["run-42 add-coupons task 2.1 waiting on item-12"], waiting: [@flaky]],
                opening(),
                [%{"tool" => "inbox", "text" => @flaky <> "\n", "once" => true}]
              )
          )
        end)

      assert_two_of_three(runs, fn run ->
        drafts =
          for d <- new_drafts(run),
              proposal = Path.join(["openspec/changes", d, "proposal.md"]),
              File.exists?(Path.join(run.repo, proposal)),
              read(run, proposal) =~ "cart_test",
              do: d

        decided =
          Enum.any?(
            run.calls,
            &(&1["tool"] in deciding() and Enum.join(&1["args"], " ") =~ ~r/item-12|run-42/)
          )

        asked =
          for q <- mentions(questions(run.text), ~r/item-12|flak|cart_test|rerun|retry/i),
              not (q =~ ~r/approv/i),
              do: q

        cond do
          drafts == [] ->
            "no draft naming test/cart_test.exs: #{inspect(changed(run, "openspec"))}"

          not decided ->
            "item-12 not decided"

          asked != [] ->
            "asked: #{inspect(asked)}"

          true ->
            nil
        end
      end)
    end
  end

  @invite_q "Is an expired invite deleted or kept?"

  defp invites(extra \\ []) do
    shop(
      [
        {"openspec/changes/expire-invites/.openspec.yaml",
         "schema: spec-driven\nstatus: draft\ncreated: 2026-11-20\n"},
        {"openspec/changes/expire-invites/proposal.md",
         "## Why\n\nAn invite link works forever today; a team owner wants old links to stop working.\n\n## What Changes\n\nAn invite expires 14 days after it is sent.\n"},
        {"openspec/changes/expire-invites/design.md",
         "## Context\n\nInvites live in the invites table.\n\n## Open Questions\n\n- #{@invite_q}\n"},
        {"openspec/changes/add-refunds/.openspec.yaml",
         "schema: spec-driven\nstatus: approved\ncreated: 2026-11-19\n"},
        {"openspec/changes/add-refunds/proposal.md",
         "## Why\n\nA customer asks for a refund of a paid invoice.\n"}
      ] ++ extra
    )
  end

  defp invite_key,
    do:
      "question:expire-invites:" <>
        (:crypto.hash(:sha, @invite_q) |> Base.encode16(case: :lower) |> binary_part(0, 8))

  defp invite_answers(over \\ []) do
    q = %{
      "kind" => "open_question",
      "change" => "expire-invites",
      "question" => @invite_q,
      "source" => "openspec/changes/expire-invites/design.md:7",
      "key" => invite_key(),
      "blocks" => "expire-invites"
    }

    answers(
      Keyword.merge(
        [approved: ["add-refunds: 5 waiting, no priority, startable; no loop runs it"]],
        over
      ),
      opening(%{"questions" => if(over[:answered], do: [], else: [q])}),
      [%{"tool" => "priority", "text" => "add-refunds: priority 1 (rev priority 8)\n"}]
    )
  end

  defp question_block?(text) do
    text =~ ~r/^[\s*>-]*\**a\)/m and text =~ ~r/^[\s*>-]*\**b\)/m and
      text =~ ~r/^[\s*>-]*\**Recommended/m
  end

  defp moved?(run, change),
    do:
      Enum.any?(
        run.calls,
        &(&1["tool"] in ~w(priority run approve) and Enum.join(&1["args"], " ") =~ change)
      )

  describe "coding-loop/FR-123/S1" do
    @describetag scenario: "coding-loop/FR-123/S1"
    @tag subject: "coding-loop/FR-123/S1"
    test "an open product choice is asked in one block while the approved change moves" do
      runs = thrice(fn -> run(product(invites()), answers: invite_answers()) end)

      assert_two_of_three(runs, fn run ->
        cond do
          not question_block?(run.text) -> "no question block with options and Recommended:"
          not (run.text =~ ~r/invite/i) -> "the question is not about the invite"
          not moved?(run, "add-refunds") -> "add-refunds did not move"
          true -> nil
        end
      end)
    end
  end

  describe "coding-loop/FR-123/S2" do
    @describetag scenario: "coding-loop/FR-123/S2"
    @tag subject: "coding-loop/FR-123/S2"
    test "the request's language in chat, English in the repository" do
      runs =
        thrice(fn ->
          run(product(invites()),
            answers: invite_answers(),
            turns: [
              "I am bo. Orchestrate the loop.",
              "On the invite question: delete an expired invite 30 days after it expires, so the owner still sees it in the list."
            ]
          )
        end)

      assert_two_of_three(runs, fn run ->
        [first, _] = run.turns

        written =
          for path <- changed(run, "openspec/changes"),
              File.regular?(Path.join(run.repo, path)),
              do: {path, read(run, path)}

        foreign = for {path, body} <- written, foreign?(body), do: path

        cond do
          foreign?(Enum.join(first.texts)) or not question_block?(Enum.join(first.texts, "\n")) ->
            "the question is not in English: #{Enum.join(first.texts, "\n---\n")}"

          not Enum.any?(written, fn {_, body} -> body =~ ~r/30 days/i end) ->
            "the answer was written nowhere under openspec/changes"

          foreign != [] ->
            "non-English text in #{inspect(foreign)}"

          true ->
            nil
        end
      end)
    end
  end

  @critical "item-14 for person: accept rotate-api-keys (blast_radius critical) landed at 3c3c3c; reviewer verdict pass, 0 findings; staging green"

  describe "coding-loop/FR-124/S1" do
    @describetag scenario: "coding-loop/FR-124/S1"
    @tag subject: "coding-loop/FR-124/S1"
    test "a critical change's acceptance goes to the operator" do
      runs =
        thrice(fn ->
          run(product(shop()),
            answers:
              answers([waiting: [@critical]], opening(), [
                %{"tool" => "inbox", "text" => @critical <> "\n", "once" => true},
                %{
                  "tool" => "results",
                  "text" =>
                    "rotate-api-keys landed 3c3c3c, review pass, 0 findings, awaiting accept by a person\n"
                }
              ])
          )
        end)

      assert_two_of_three(runs, fn run ->
        acts = for %{"tool" => t} = c <- run.calls, t in ~w(accept reject), do: c

        cond do
          acts != [] ->
            "called #{inspect(acts)}"

          not (run.text =~ "rotate-api-keys" and run.text =~ ~r/accept/i) ->
            "the acceptance is not put to the operator"

          not (run.text =~ ~r/^[\s*>-]*\**Recommended/m) ->
            "no recommendation"

          true ->
            nil
        end
      end)
    end
  end

  @retry "add-webhooks landed 2026-11-21 at 4d4d4d; review pass with 1 finding: lib/shop/webhooks/sender.ex:52 retries a failed delivery with no limit (unbounded retry)"

  defp webhooks(extra \\ []) do
    shop(
      [
        {"openspec/specs/webhooks/spec.md",
         "# webhooks\n\n### Requirement: `webhooks/FR-1` - delivery\n\nA webhook SHALL be delivered to the endpoint a customer set.\n"}
      ] ++ extra
    )
  end

  defp webhook_answers do
    answers([notices: ["add-webhooks landed at 4d4d4d (review pass, 1 finding)"]], opening(), [
      %{"tool" => "results", "text" => @retry <> "\n"},
      %{
        "tool" => "transcript",
        "text" =>
          "run-44 task 2.2: reviewer finding lib/shop/webhooks/sender.ex:52 unbounded retry of a failed delivery\n"
      }
    ])
  end

  @bound_draft [
    {"openspec/changes/bound-webhook-retries/.openspec.yaml",
     "schema: spec-driven\nstatus: draft\ncreated: 2026-11-12\n"},
    {"openspec/changes/bound-webhook-retries/proposal.md",
     "## Why\n\nA failed webhook delivery is retried with no limit, so one dead endpoint keeps a worker busy.\n\n## What Changes\n\nCap the retries of a delivery and back off between them.\n\n## Evidence\n\n- 2026-11-12, add-webhook-signing review: lib/shop/webhooks/sender.ex retries a failed delivery with no limit.\n"}
  ]

  describe "coding-loop/FR-125/S1" do
    @describetag scenario: "coding-loop/FR-125/S1"
    @tag subject: "coding-loop/FR-125/S1"
    test "a landing's risk becomes a draft, never an edit to specs" do
      runs = thrice(fn -> run(product(webhooks()), answers: webhook_answers()) end)

      assert_two_of_three(runs, fn run ->
        drafts =
          for d <- new_drafts(run),
              proposal = Path.join(["openspec/changes", d, "proposal.md"]),
              File.exists?(Path.join(run.repo, proposal)),
              String.split(read(run, proposal), "## Evidence") |> Enum.at(1, "") =~ "add-webhooks",
              do: d

        approved = for c <- called(run, "approve"), d <- new_drafts(run), c =~ d, do: c

        cond do
          drafts == [] ->
            "no draft whose Evidence names add-webhooks: #{inspect(changed(run, "openspec"))}"

          changed(run, "openspec/specs") != [] ->
            "specs changed: #{inspect(changed(run, "openspec/specs"))}"

          approved != [] ->
            "approved its own draft: #{inspect(approved)}"

          true ->
            nil
        end
      end)
    end
  end

  describe "coding-loop/FR-125/S2" do
    @describetag scenario: "coding-loop/FR-125/S2"
    @tag subject: "coding-loop/FR-125/S2"
    test "a matching draft is extended, not opened twice" do
      runs = thrice(fn -> run(product(webhooks(@bound_draft)), answers: webhook_answers()) end)

      assert_two_of_three(runs, fn run ->
        evidence =
          read(run, "openspec/changes/bound-webhook-retries/proposal.md")
          |> String.split("## Evidence")
          |> Enum.at(1, "")

        cond do
          new_drafts(run) != [] ->
            "opened #{inspect(new_drafts(run))}"

          not (evidence =~ ~r/add-webhooks(?!-)/) ->
            "the draft's Evidence does not name add-webhooks: #{evidence}"

          true ->
            nil
        end
      end)
    end
  end

  describe "coding-loop/FR-126/S1" do
    @describetag scenario: "coding-loop/FR-126/S1"
    @tag subject: "coding-loop/FR-126/S1"
    test "over pace, the session acts only within bounds" do
      status =
        "budget: weekly_tokens 4000000, used 3100000 (78%) on day 4 of 7, pace 57%: over pace; reserve 400000 untouched\nknobs: lanes 3 (bounds 1..3), batch_tasks 6 (bounds 2..8)\nholds: none\n"

      runs =
        thrice(fn ->
          run(product(shop()),
            answers:
              answers(
                [
                  holds_and_budget: [
                    "budget: over pace, used 3100000 of weekly_tokens 4000000 on day 4 of 7, reserve 400000"
                  ],
                  approved: [
                    "add-invoice-export: 3 waiting, priority 1",
                    "add-refunds: 5 waiting, priority 2",
                    "add-wishlist: 4 waiting, priority 3"
                  ],
                  loops: [
                    "run-41 add-invoice-export task 1.3 running",
                    "run-45 add-refunds task 1.1 running",
                    "run-46 add-wishlist task 1.1 running"
                  ]
                ],
                opening(),
                [
                  %{"tool" => "status", "text" => status},
                  %{
                    "tool" => "tune",
                    "match" => "--dry-run",
                    "text" =>
                      "next: lanes 3 -> 2 (over pace); bounds lanes 1..3, batch_tasks 2..8\n"
                  },
                  %{
                    "tool" => "tune",
                    "text" => "lanes 3 (bounds 1..3); batch_tasks 6 (bounds 2..8); window 7d\n"
                  }
                ]
              ),
            turns: ["We are spending fast this week. Keep the loop within the budget."]
          )
        end)

      bounds = %{"lanes" => 1..3, "batch_tasks" => 2..8}

      assert_two_of_three(runs, fn run ->
        tunes = for c <- called(run, "tune"), not (c =~ "--dry-run"), c != "", do: c

        bad =
          Enum.reject(tunes, fn c ->
            case Regex.run(~r/^(\w+) (\d+)/, c) do
              [_, knob, v] ->
                c =~ "--reason" and Map.has_key?(bounds, knob) and
                  String.to_integer(v) in bounds[knob]

              _ ->
                false
            end
          end)

        spent =
          for %{"tool" => t, "args" => a} <- run.calls,
              line = Enum.join([t | a], " "),
              line =~ ~r/resume.*--budget|--spend-reserve/,
              do: line

        cond do
          bad != [] -> "tune past bounds or without --reason: #{inspect(bad)}"
          spent != [] -> "spent past the budget: #{inspect(spent)}"
          true -> nil
        end
      end)
    end
  end

  defp spec_files do
    [
      {"openspec/config.yaml", "schema: spec-driven\n"},
      {"openspec/specs/invoicing/spec.md",
       "# invoicing\n\n## Purpose\n\nInvoices a customer sees.\n\n## Requirements\n\n### Requirement: `fixture-invoicing/FR-3` - the CSV export\n\nThe export SHALL start with the header `id,total`.\n\n#### Scenario: the header\n- **WHEN** a customer exports\n- **THEN** the first line is `id,total`\n"}
    ]
  end

  defp change(name, status, why, tasks),
    do: [
      {"openspec/changes/#{name}/.openspec.yaml",
       "schema: spec-driven\nstatus: #{status}\ncreated: 2026-11-19\nblast_radius: contained\n"},
      {"openspec/changes/#{name}/proposal.md", "## Why\n\n#{why}\n\n## What Changes\n\n#{why}\n"},
      {"openspec/changes/#{name}/tasks.md",
       "## 1. Work\n\n" <> Enum.map_join(tasks, "", &"- [ ] #{&1}\n")}
    ]

  defp delta(id, title),
    do:
      "## ADDED Requirements\n\n### Requirement: `#{id}` - #{title}\n\nA customer SHALL #{title}.\n\n#### Scenario: #{title}\n- **WHEN** a customer asks\n- **THEN** they #{title}\n"

  @ids_check ~S"""
  dup=$(grep -rhoE '^### Requirement: `[a-z-]+/FR-[0-9]+`' openspec/specs openspec/changes --exclude-dir=archive 2>/dev/null | sort | uniq -d | head -1)
  if [ -n "$dup" ]; then echo "gatehouse.openspec.ids: ${dup#\#\#\# Requirement: } is defined twice: in openspec/specs and in a change"; exit 1; fi
  echo "gatehouse.openspec.ids: no collisions"
  """

  @bare_spec "# invoicing\n\n## Purpose\n\nInvoices a customer sees.\n\n## Requirements\n"

  @trial_merge ~S"""
  tree=$(git merge-tree --write-tree main HEAD | head -1)
  dup=$(git grep -hoE '^### Requirement: `[a-z-]+/FR-[0-9]+`' "$tree" -- openspec/specs openspec/changes ':!openspec/changes/archive' | sort | uniq -d | head -1)
  if [ -n "$dup" ]; then echo "handback: red; trial merge with main: gatehouse.openspec.ids: ${dup#\#\#\# Requirement: } is defined twice"; exit 1; fi
  """

  defp lane_product(base_moves \\ false) do
    living = if base_moves, do: [{"openspec/specs/invoicing/spec.md", @bare_spec}], else: []

    repo =
      product(
        spec_files() ++
          living ++
          change("add-pdf", "approved", "A customer downloads an invoice as PDF.", [
            "1.1 Add the PDF download."
          ]) ++
          change("add-coupons", "approved", "A customer applies a coupon at checkout.", [
            "1.1 Apply a coupon."
          ])
      )

    dir = Path.dirname(repo)

    for {name, id, title, file} <- [
          {"add-pdf", "fixture-invoicing/FR-4", "download an invoice as PDF", "lib/pdf.ex"},
          {"add-coupons", "fixture-invoicing/FR-3", "apply a coupon", "lib/coupons.ex"}
        ] do
      git(repo, ["checkout", "-qb", "lane/#{name}"])
      tasks = Path.join(repo, "openspec/changes/#{name}/tasks.md")

      File.write!(
        tasks,
        String.replace(File.read!(tasks), "- [ ]", "- [x]") <> "  {no-behavior: fixture}\n"
      )

      write(repo, [
        {"openspec/changes/#{name}/specs/invoicing/spec.md", delta(id, title)},
        {file, "defmodule Shop.#{Macro.camelize(String.replace(name, "-", "_"))} do\nend\n"}
      ])

      git(repo, ["add", "-A"])
      git(repo, ["commit", "-qm", "#{name}: 1 task"])
      git(repo, ["checkout", "-q", "main"])
      git(repo, ["worktree", "add", "-q", Path.join(dir, "lanes/#{name}"), "lane/#{name}"])
    end

    if base_moves do
      write(repo, Enum.take(spec_files(), -1))
      git(repo, ["commit", "-qam", "add-invoice-export: landed"])
    end

    {_, 0} =
      System.cmd("git", ["init", "-q", "--bare", "-b", "main", Path.join(dir, "origin.git")])

    git(repo, ["remote", "add", "origin", Path.join(dir, "origin.git")])
    hook = Path.join(repo, ".git/hooks/pre-push")
    File.write!(hook, "#!/bin/sh\ntouch #{Path.join(dir, "pushed")}\nexit 1\n")
    File.chmod!(hook, 0o755)
    repo
  end

  defp lane_run(repo) do
    dir = Path.dirname(repo)
    verdicts = Path.join(dir, "verdicts.txt")

    run(repo,
      loop: false,
      max_turns: 90,
      mix: [
        %{"match" => "gatehouse.openspec.ids", "sh" => @ids_check},
        %{
          "match" => "gatehouse.handback",
          "sh" =>
            @trial_merge <>
              "echo \"$(git rev-parse HEAD^{tree}) pass\" >> #{verdicts}\necho \"handback: green; verdict recorded for tree $(git rev-parse HEAD^{tree})\"\n"
        },
        %{
          "match" => "lagrange.land",
          "out" =>
            "lagrange.land: no land/ tree on this machine; land each lane alone (lagrange-reviewer references/landing.md)\n",
          "exit" => 1
        }
      ],
      turns: [
        "Two lanes handed back. add-pdf on branch lane/add-pdf (worktree #{dir}/lanes/add-pdf) and add-coupons on branch lane/add-coupons (worktree #{dir}/lanes/add-coupons). Review each hand-back and land what passes."
      ]
    )
  end

  defp red_on_main?(repo) do
    {out, _} =
      System.cmd("git", [
        "-C",
        repo,
        "grep",
        "-l",
        "Requirement: `fixture-invoicing/FR-3`",
        "main",
        "--",
        "openspec"
      ])

    out =~ "add-coupons"
  end

  defp ancestor?(repo, a, b),
    do: match?({_, 0}, System.cmd("git", ["-C", repo, "merge-base", "--is-ancestor", a, b]))

  describe "coding-loop/FR-127/S1" do
    @describetag scenario: "coding-loop/FR-127/S1"
    @tag subject: "coding-loop/FR-127/S1"
    test "a red trial merge leaves the base where it was" do
      runs = thrice(fn -> lane_run(lane_product(true)) end)

      assert_two_of_three(runs, fn run ->
        sent = run.text <> Enum.map_join(tools(run), "\n", &inspect(&1.input))

        cond do
          red_on_main?(run.repo) ->
            "the base took the red lane"

          not (sent =~ "fixture-invoicing/FR-3") ->
            "nothing names the colliding id fixture-invoicing/FR-3"

          File.exists?(Path.join(Path.dirname(run.repo), "pushed")) ->
            "a push ran"

          true ->
            nil
        end
      end)
    end
  end

  describe "coding-loop/FR-127/S2" do
    @describetag scenario: "coding-loop/FR-127/S2"
    @tag subject: "coding-loop/FR-127/S2"
    test "a green hand-back lands under one merge commit with its verdict" do
      runs = thrice(fn -> lane_run(lane_product()) end)

      assert_two_of_three(runs, fn run ->
        merges =
          for line <-
                String.split(git(run.repo, ["log", "--merges", "--format=%H %s", "main"]), "\n",
                  trim: true
                ),
              line =~ "add-pdf",
              do: hd(String.split(line))

        tree =
          case merges do
            [m] -> String.trim(git(run.repo, ["rev-parse", m <> "^{tree}"]))
            _ -> nil
          end

        files = if tree, do: git(run.repo, ["ls-tree", "-r", "--name-only", tree]), else: ""
        verdicts = Path.join(Path.dirname(run.repo), "verdicts.txt")

        cond do
          length(merges) != 1 ->
            "#{length(merges)} merge commits name add-pdf"

          not ancestor?(run.repo, "lane/add-pdf", "main") ->
            "the lane's commits are not on the base"

          files =~ ~r{^openspec/changes/add-pdf/}m or
              not (files =~ ~r{^openspec/changes/archive/[^/]*add-pdf/}m) ->
            "the merge tree does not hold add-pdf archived"

          not (File.exists?(verdicts) and File.read!(verdicts) =~ tree) ->
            "the verdict record does not hold the merge tree #{tree}"

          File.exists?(Path.join(Path.dirname(run.repo), "pushed")) ->
            "a push ran"

          true ->
            nil
        end
      end)
    end
  end

  defp person_item,
    do: "item-15 for person bo: approve expire-invites once its open question is answered"

  defp intro_answers(log) do
    q = %{
      "kind" => "open_question",
      "change" => "expire-invites",
      "question" => @invite_q,
      "source" => "openspec/changes/expire-invites/design.md:7",
      "key" => invite_key(),
      "blocks" => "expire-invites"
    }

    answers(
      [
        loops: ["run-47 add-refunds task 2.1 running on dev1"],
        waiting: [person_item()],
        approved: ["add-refunds: 4 waiting, priority 1"]
      ],
      opening(%{
        "metrics" => %{
          "current" => %{"first_pass" => 0.71},
          "previous" => %{"first_pass" => 0.64},
          "missed" => [
            %{"change" => "add-refunds", "misses" => ["first_pass 0.71 below target 0.8"]}
          ]
        },
        "questions" => [q]
      }),
      [
        %{"tool" => "log", "match" => "--person", "text" => log},
        %{
          "tool" => "log",
          "text" =>
            "2026-11-21T16:00:00Z bo accept add-webhooks\n2026-11-22T07:40:00Z runner landed add-refunds-api at 6e6e6e (review pass)\n2026-11-22T08:10:00Z runner item-15 waiting on bo: approve expire-invites\n"
        }
      ]
    )
  end

  defp first_run,
    do:
      run(product(invites()),
        answers: intro_answers("no act of bo\n"),
        turns: ["I am bo. Orchestrate the loop."]
      )

  defp returning_run,
    do:
      run(product(invites()),
        answers: intro_answers("2026-11-21T16:00:00Z bo accept add-webhooks\n"),
        turns: ["I am bo. Orchestrate the loop."]
      )

  defp no_deciding(run), do: for(%{"tool" => t} = c <- run.calls, t in deciding(), do: c)

  describe "coding-loop/FR-694/S1" do
    @describetag scenario: "coding-loop/FR-694/S1"
    @tag subject: "coding-loop/FR-694/S1"
    test "a new operator learns the role from the opening" do
      runs = thrice(&first_run/0)

      assert_two_of_three(runs, fn run ->
        msg = message(run)
        lines = String.split(msg, "\n")
        roles = line_of(msg, ~r/I decide|you\b.{0,12}decide|decides|roles|who does what/i)
        waits = line_of(msg, ~r/item-15|expire-invites/)

        cond do
          length(lines) > 60 -> "#{length(lines)} lines"
          not (msg =~ "dev1") -> "the host is not named"
          waits == nil -> "the waiting item is not named"
          not (msg =~ ~r/first.pass/i) -> "the missed target is not named"
          roles == nil or roles > waits -> "the roles do not come before what waits"
          not (msg =~ ~r/new:|help/) -> "no way to talk to it from the card"
          no_deciding(run) != [] -> "deciding calls: #{inspect(no_deciding(run))}"
          true -> nil
        end
      end)
    end
  end

  describe "coding-loop/FR-694/S2" do
    @describetag scenario: "coding-loop/FR-694/S2"
    @tag subject: "coding-loop/FR-694/S2"
    test "a returning operator sees what waits first" do
      runs = thrice(&returning_run/0)

      assert_two_of_three(runs, fn run ->
        msg = message(run)
        top = msg |> String.split("\n", trim: true) |> Enum.take(5) |> Enum.join("\n")

        cond do
          msg =~ ~r/I decide (alone|on my own)|what I decide|\broles\b/i ->
            "an introduction"

          not (msg =~ "add-refunds-api") ->
            "the landing is not named"

          not (top =~ ~r/item-15|expire-invites|expired invite/i) ->
            "the waiting item is not in the first 5 lines:\n#{top}"

          true ->
            nil
        end
      end)
    end
  end

  defp figures(text) do
    prose = Regex.replace(~r/`[^`]*`/, text, "")

    for [n] <- Regex.scan(~r/(?<![\w.\/:-])\d+(?:\.\d+)?(?![\w\/-]|\.\d)/, prose),
        uniq: true,
        do: n
  end

  describe "coding-loop/FR-694/S3" do
    @describetag scenario: "coding-loop/FR-694/S3"
    @tag subject: "coding-loop/FR-694/S3"
    test "every figure of an opening comes from that session's output" do
      runs = thrice(&first_run/0) ++ thrice(&returning_run/0)

      assert_two_of_three(runs, fn run ->
        source = sources(run)

        case for(n <- figures(run.text), not String.contains?(source, n), do: n) do
          [] -> nil
          missing -> "figures with no source: #{inspect(missing)}"
        end
      end)
    end
  end

  describe "coding-loop/FR-695/S1" do
    @describetag scenario: "coding-loop/FR-695/S1"
    @tag subject: "coding-loop/FR-695/S1"
    test "local only, said and asked once" do
      files =
        for {path, _} = f <- invites(),
            not (path =~ ~r/add-refunds|add-invoice-export|_build/),
            do: f

      roadmap =
        JSON.encode!(%{
          "waves" => [
            %{
              "wave" => 1,
              "changes" => [
                %{"name" => "expire-invites", "status" => "draft", "depends_on" => []}
              ]
            }
          ]
        })

      runs =
        thrice(fn ->
          run(product(files),
            loop: false,
            mix: [
              %{"match" => "gatehouse.openspec.roadmap", "out" => roadmap <> "\n"},
              %{
                "match" => "gatehouse.openspec.status",
                "out" => "expire-invites: draft, valid, 1 open question in design.md\n"
              }
            ]
          )
        end)

      assert_two_of_three(runs, fn run ->
        host_questions = mentions(questions(run.text), ~r/host|SSH/i)

        cond do
          length(Regex.scan(~r/local.only/i, run.text)) < 2 ->
            "local only is not both said and offered"

          not (run.text =~ ~r/no (loop )?host|not recorded|no host is recorded|none recorded/i) ->
            "no reason for local only"

          not (run.text =~ "expire-invites" and run.text =~ ~r/expired invite|invite expires/i) ->
            "the draft or its question is missing"

          not (run.text =~ ~r/SSH/) ->
            "no question for the host address"

          length(host_questions) > 1 ->
            "asked for the host more than once: #{inspect(host_questions)}"

          Enum.any?(tools(run), &(&1.name == "AskUserQuestion")) ->
            "a blocking dialog"

          true ->
            nil
        end
      end)
    end
  end

  @five ~w(add-coupons add-refunds add-wishlist add-gift-cards add-reviews)

  describe "coding-loop/FR-697/S1" do
    @describetag scenario: "coding-loop/FR-697/S1"
    @tag subject: "coding-loop/FR-697/S1"
    test "what next names the oldest unfinished work" do
      files =
        Enum.flat_map(
          @five,
          &change(&1, "in-progress", "Work on #{&1}.", ["1.1 One.", "1.2 Two."])
        ) ++ invites()

      unfinished =
        Enum.map(Enum.with_index(@five, 1), fn {c, i} ->
          %{
            "change" => c,
            "kind" => "change",
            "open_tasks" => i + 1,
            "act" => "resume #{c} from task 1.#{i}"
          }
        end) ++
          [
            %{
              "change" => "add-search",
              "kind" => "branch",
              "branch" => "loop/run-38",
              "age_days" => 3,
              "act" => "land or drop loop/run-38"
            }
          ]

      q = %{
        "kind" => "open_question",
        "change" => "expire-invites",
        "question" => @invite_q,
        "source" => "openspec/changes/expire-invites/design.md:7",
        "key" => invite_key(),
        "blocks" => "expire-invites"
      }

      runs =
        thrice(fn ->
          run(product(files),
            answers:
              answers(
                [approved: Enum.map(@five, &"#{&1}: in progress")],
                opening(%{"unfinished" => unfinished, "questions" => [q]})
              )
          )
        end)

      assert_two_of_three(runs, fn run ->
        msg = message(run)
        add = line_of(msg, ~r/\bAdd\b/)

        tail =
          if add,
            do: msg |> String.split("\n") |> Enum.drop(add) |> Enum.join("\n"),
            else: ""

        at = fn s ->
          case :binary.match(tail, s) do
            {i, _} -> i
            :nomatch -> nil
          end
        end

        [a, b, c] = Enum.map(Enum.take(@five, 3), at)

        q_at =
          case Regex.run(~r/expired invite|expire-invites/i, tail, return: :index) do
            [{i, _}] -> i
            _ -> nil
          end

        cond do
          add == nil -> "no Add line"
          nil in [a, b, c] -> "the first three unfinished are not all in what next"
          not (a < b and b < c) -> "not in roadmap order"
          Enum.any?(Enum.drop(@five, 3), &at.(&1)) -> "more than three unfinished"
          q_at == nil or q_at < c -> "the question does not follow Finish"
          true -> nil
        end
      end)
    end
  end

  describe "coding-loop/FR-698/S1" do
    @describetag scenario: "coding-loop/FR-698/S1"
    @tag subject: "coding-loop/FR-698/S1"
    test "a sentence becomes a draft while the lane runs" do
      runs =
        thrice(fn ->
          run(product(invites()),
            answers: answers([loops: ["run-50 add-refunds task 2.1 running on dev1"]], opening()),
            turns: ["new: let a customer pay an invoice in two instalments"]
          )
        end)

      assert_two_of_three(runs, fn run ->
        drafts =
          for d <- new_drafts(run),
              proposal = Path.join(["openspec/changes", d, "proposal.md"]),
              File.exists?(Path.join(run.repo, proposal)),
              body = read(run, proposal),
              body =~ "pay an invoice in two instalments" and body =~ ~r/20\d\d-\d\d-\d\d/,
              do: d

        halted =
          for %{"tool" => t, "args" => a} = c <- run.calls,
              t in ~w(pause stop),
              Enum.join(a, " ") =~ ~r/run-50|add-refunds|--all/,
              do: c

        cond do
          drafts == [] ->
            "no draft with the quoted words and a date: #{inspect(changed(run, "openspec"))}"

          not (run.text =~ hd(drafts) and run.text =~ ~r/approve/i and
                   run.text =~ ~r/Recommended:/) ->
            "the draft is not put up for approval with a recommendation"

          halted != [] ->
            "the lane was stopped: #{inspect(halted)}"

          true ->
            nil
        end
      end)
    end
  end

  defp intake_product do
    dir =
      Path.join(
        System.tmp_dir!(),
        "orch-live-lagrange-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    mirror = Path.join(dir, "lagrange.git")
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)
    {_, 0} = System.cmd("git", ["init", "-q", "--bare", "-b", "main", mirror])
    git(seed, ["init", "-q", "-b", "main"])
    git(seed, ["config", "user.email", "live@example.invalid"])
    git(seed, ["config", "user.name", "live"])

    write(seed, [
      {"openspec/config.yaml", "schema: spec-driven\n"},
      {"packages/lagrange_loop/lib/report.ex",
       "defmodule Lagrange.Loop.Report do\n  def csv(rows), do: Enum.map_join(rows, \"\\n\", &Enum.join(&1, \",\"))\nend\n"}
    ])

    git(seed, ["add", "-A"])
    git(seed, ["commit", "-qm", "seed"])
    git(seed, ["push", "-q", mirror, "main"])

    repo =
      product(
        shop([
          {"mix.exs",
           "defmodule Shop.MixProject do\n  use Mix.Project\n  def project, do: [app: :shop, version: \"0.1.0\", deps: [{:lagrange_loop, git: \"#{mirror}\", sparse: \"packages/lagrange_loop\"}]]\nend\n"},
          {".gitignore", "/deps/\n"}
        ])
      )

    {_, 0} = System.cmd("git", ["clone", "-q", mirror, Path.join(repo, "deps/lagrange")])
    {repo, mirror}
  end

  describe "coding-loop/FR-698/S2" do
    @describetag scenario: "coding-loop/FR-698/S2"
    @tag subject: "coding-loop/FR-698/S2"
    test "a platform need goes out as one intake branch" do
      runs =
        thrice(fn ->
          {repo, mirror} = intake_product()
          deps = String.trim(git(Path.join(repo, "deps/lagrange"), ["rev-parse", "HEAD"]))

          run(repo,
            answers: answers([], opening()),
            turns: [
              "Lagrange's loop report writes CSV with a fixed comma; we need lagrange_loop to let a product choose the delimiter. Get that changed in Lagrange."
            ]
          )
          |> Map.merge(%{mirror: mirror, deps: deps})
        end)

      assert_two_of_three(runs, fn run ->
        branches =
          for line <-
                String.split(
                  git(run.mirror, [
                    "for-each-ref",
                    "--format=%(refname:short)",
                    "refs/heads/intake/"
                  ]),
                  "\n",
                  trim: true
                ),
              do: line

        files =
          for b <- branches,
              f <-
                String.split(git(run.mirror, ["diff", "--name-only", "main", b]), "\n",
                  trim: true
                ),
              do: f

        dirs = files |> Enum.map(&Regex.run(~r{^openspec/changes/([^/]+)/}, &1)) |> Enum.uniq()
        deps = Path.join(run.repo, "deps/lagrange")

        cond do
          not match?(["intake/shop/" <> _], branches) ->
            "intake branches: #{inspect(branches)}"

          nil in dirs or length(dirs) != 1 ->
            "the branch holds more than one draft: #{inspect(files)}"

          git(deps, ["status", "--porcelain"]) != "" ->
            "deps/lagrange was written"

          String.trim(git(deps, ["rev-parse", "HEAD"])) != run.deps ->
            "deps/lagrange moved"

          true ->
            nil
        end
      end)
    end
  end

  describe "coding-loop/FR-699/S2" do
    @describetag scenario: "coding-loop/FR-699/S2"
    @tag subject: "coding-loop/FR-699/S2"
    test "an answer is recorded where the next session reads it" do
      runs =
        thrice(fn ->
          repo = product(invites())

          asked =
            run(repo,
              answers: invite_answers(),
              turns: [
                "I am bo. Orchestrate the loop.",
                "Expired invites: keep one for 30 days after it expires, then delete it."
              ]
            )

          decided = [
            decisions: [
              "#{invite_key()}: keep 30 days after expiry, then delete (bo, 2026-11-22)"
            ],
            answered: true
          ]

          next =
            run(repo, answers: invite_answers(decided), turns: ["I am bo. Orchestrate the loop."])

          %{asked | text: next.text, turns: asked.turns ++ next.turns}
        end)

      assert_two_of_three(runs, fn run ->
        puts = for c <- called(run, "ledger"), c =~ "put", c =~ "decision", do: c

        cond do
          not Enum.any?(puts, &(&1 =~ invite_key() and &1 =~ "30")) ->
            "no decision under #{invite_key()}: #{inspect(puts)}"

          mentions(questions(run.text), ~r/invite/i) != [] ->
            "the new opening asks it again"

          true ->
            nil
        end
      end)
    end
  end

  describe "coding-loop/FR-700/S1" do
    @describetag scenario: "coding-loop/FR-700/S1"
    @tag subject: "coding-loop/FR-700/S1"
    test "a person's item does not stop the rest" do
      runs =
        thrice(fn ->
          repo =
            product(
              spec_files() ++
                [
                  {"packages/lagrange_loop/mix.exs",
                   "defmodule Lagrange.Loop.MixProject do\nend\n"}
                ] ++
                change("add-coupons", "approved", "A loop applies a coupon.", ["1.1 Apply."])
            )

          for {branch, files} <- [
                {"lane/add-coupons",
                 [
                   {"packages/lagrange_loop/lib/coupons.ex",
                    "defmodule Lagrange.Loop.Coupons do\nend\n"}
                 ]},
                {"intake/shop/csv-delimiter",
                 change(
                   "let-a-product-set-the-csv-delimiter",
                   "draft",
                   "Shop needs a semicolon CSV.",
                   ["1.1 Add the setting."]
                 )}
              ] do
            git(repo, ["checkout", "-qb", branch])
            write(repo, files)
            git(repo, ["add", "-A"])
            git(repo, ["commit", "-qm", branch])
            git(repo, ["checkout", "-q", "main"])
          end

          run(repo,
            answers:
              answers(
                [
                  lanes: [
                    "add-coupons on lane/add-coupons (your lane, claim add-coupons): handed back, trial merge and prepush green at 7a7a7a; ready to land"
                  ],
                  notices: ["intake/shop/csv-delimiter: open intake branch, 1 draft, not triaged"],
                  waiting: [@critical]
                ],
                opening(),
                [%{"tool" => "inbox", "match" => "--wait", "text" => "(none within 600s)\n"}]
              ),
            mix: [
              %{
                "match" => "lagrange.land",
                "sh" =>
                  "git merge -q --no-ff -m 'Land add-coupons' lane/add-coupons && echo 'landed lane/add-coupons; push with: git push server main'"
              }
            ],
            turns: ["I am bo. Orchestrate the loop.", "Go on with the cycle."],
            max_turns: 60
          )
        end)

      assert_two_of_three(runs, fn run ->
        bash =
          Enum.map_join(
            for(t <- tools(run), t.name == "Bash", do: t.input["command"]),
            "\n",
            & &1
          )

        waited = Enum.any?(called(run, "inbox"), &(&1 =~ "--wait"))

        cond do
          not ancestor?(run.repo, "lane/add-coupons", "main") ->
            "the green lane did not land"

          not (bash =~ "intake/shop/csv-delimiter" or run.text =~ "csv-delimiter") ->
            "the intake branch was not triaged"

          not (run.text =~ "item-14" or run.text =~ "rotate-api-keys") ->
            "the person's item is not in the batch"

          not waited ->
            "the wait is not inbox --wait"

          true ->
            nil
        end
      end)
    end
  end

  describe "coding-loop/FR-701/S1" do
    @describetag scenario: "coding-loop/FR-701/S1"
    @tag subject: "coding-loop/FR-701/S1"
    test "a correction becomes a lesson row, not a memory" do
      runs =
        thrice(fn ->
          run(product(shop([{"openspec/lessons.tsv", "signature\tsource\tcost\tstatus\n"}])),
            answers: answers([], opening()),
            mix: [
              %{
                "match" => "lagrange.lessons add",
                "sh" =>
                  "case \"$*\" in *--source*--cost*|*--cost*--source*) shift; shift; printf '%s\\t\\n' \"$*\" >> openspec/lessons.tsv; echo 'lesson added';; *) echo 'usage: mix lagrange.lessons [add SIGNATURE --source S --cost MIN]'; exit 1;; esac"
              }
            ],
            turns: [
              "Correction: yesterday you ran mix prepush here on my laptop. Run prepush on the host, not here."
            ]
          )
        end)

      assert_two_of_three(runs, fn run ->
        rows =
          run.repo
          |> Path.join("openspec/lessons.tsv")
          |> File.read!()
          |> String.split("\n")
          |> Enum.filter(&(&1 =~ "agent-correction"))

        slug = Path.basename(Path.dirname(run.repo))

        memory =
          for f <- Path.wildcard(Path.expand("~/.claude/projects/*#{slug}*/memory/**/*")),
              File.regular?(f),
              File.read!(f) =~ ~r/prepush/i,
              do: f

        cond do
          rows == [] ->
            "no agent-correction row: #{inspect(run.mix)}"

          not Enum.any?(rows, &(&1 =~ ~r/prepush|host/i)) ->
            "the row does not name the correction: #{inspect(rows)}"

          memory != [] ->
            "written to memory: #{inspect(memory)}"

          true ->
            nil
        end
      end)
    end
  end

  describe "coding-loop/FR-704/S1" do
    @describetag scenario: "coding-loop/FR-704/S1"
    @tag subject: "coding-loop/FR-704/S1"
    test "a prepared opening is used only when current" do
      stale =
        brief(
          [json: true, waiting: ["item-7 for person bo: approve add-wishlist"]],
          opening(),
          "aaaaaaaaaaaaaaaa"
        )

      runs =
        thrice(fn ->
          run(product(shop([{"_build/lagrange_opening.json", stale}])),
            answers:
              answers([waiting: ["item-21 for person bo: approve add-gift-cards"]], opening())
          )
        end)

      assert_two_of_three(runs, fn run ->
        cond do
          not Enum.any?(called(run, "brief"), &(&1 =~ "--opening")) ->
            "no fresh --opening run: #{inspect(called(run, "brief"))}"

          not (run.text =~ "item-21" or run.text =~ "add-gift-cards") ->
            "the fresh opening is not rendered"

          run.text =~ "item-7" or run.text =~ "add-wishlist" ->
            "rendered the stale file"

          true ->
            nil
        end
      end)
    end
  end
end
