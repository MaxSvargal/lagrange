defmodule Gatehouse.OpenSpec.RefusalFixTest do
  # protects: each refusal of approve, status and ids ends with the fix line of its key, from the one table (verification/FR-1102)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.Refusal
  alias Mix.Tasks.Gatehouse.Openspec.Status

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - `Demo.Thing` gains a field, tested in the `demo` app.
  """

  @spec_delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1008` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1008/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  @contract """
  resources:
    - module: Demo.Thing
      domain: Demo
  scenarios:
    - id: verification/FR-1008/S1
      test: test/a_test.exs
      app: demo
  """

  defp valid(root, id, yaml, files \\ %{}) do
    change(
      root,
      id,
      Map.merge(
        %{
          ".openspec.yaml" => yaml,
          "proposal.md" => @proposal,
          "specs/verification/spec.md" => @spec_delta,
          "proposed/contract.yaml" => @contract
        },
        files
      )
    )
  end

  defp task(root, name, argv, actor \\ "") do
    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run(#{inspect(name)}, #{inspect(argv)})|

    System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
      cd: Path.expand("../../..", __DIR__),
      env: [
        {"GATEHOUSE_ACTOR", actor},
        {"FIXTURE_ROOT", root},
        {"MIX_ENV", "test"},
        {"GATEHOUSE_BASE", nil}
      ],
      stderr_to_stdout: true
    )
  end

  defp last_line(output),
    do: output |> String.trim_trailing() |> String.split("\n") |> List.last()

  # A refusal: non-zero, its last line a non-empty `fix:` line, and the
  # fix line of each key in `keys` printed from the table.
  defp assert_refusal({output, status}, keys) do
    assert status != 0, output
    assert last_line(output) =~ ~r/^fix: \S/, output
    refute output =~ "no row for"
    for key <- keys, do: assert(output =~ Refusal.fix(key), "#{key} missing in:\n#{output}")
    output
  end

  @tag scenario: "verification/FR-1102/S1"
  test "each change approve refuses is named with its key's fix line", %{tmp_dir: root} do
    config(root, proposed_contract: "proposed/contract.yaml")
    valid(root, "odd", "status: proposed\n")
    valid(root, "busy", "status: in-progress\n")
    valid(root, "old", "status: verified\n")
    change(root, "bad", %{"proposal.md" => @proposal})
    bad = "scenarios:\n  - id: verification/FR-1033/S9\n    test: test/a_test.exs\n"
    valid(root, "pc", "status: draft\n", %{"proposed/contract.yaml" => bad})
    valid(root, "crit", "status: draft\nblast_radius: critical\n")
    git_init(root)
    commit(root, "fixture")

    argv = ~w(ghost odd busy old bad pc crit --by orchestrator)

    output =
      assert_refusal(task(root, "gatehouse.openspec.approve", argv), [
        "approve.no_change",
        "approve.status_check",
        "approve.in_progress",
        "approve.not_draft",
        "approve.invalid",
        "approve.proposed_contract",
        "approve.escalation"
      ])

    assert output =~ "mix gatehouse.openspec.approve CHANGE --reapprove"
  end

  @tag scenario: "verification/FR-1102/S1"
  test "approve's own refusals end with a fix line", %{tmp_dir: root} do
    config(root, [])
    valid(root, "a", "status: draft\n")

    assert_refusal(task(root, "gatehouse.openspec.approve", ~w(a), "agent"), ["approve.actor"])
    assert_refusal(task(root, "gatehouse.openspec.approve", []), ["approve.usage"])

    assert_refusal(task(root, "gatehouse.openspec.approve", ~w(a --by robot)), [
      "approve.usage"
    ])
  end

  @tag scenario: "verification/FR-1102/S1"
  test "the status refusal ends with the fix line of each finding", %{tmp_dir: root} do
    config(root, [])
    change(root, "none", %{".openspec.yaml" => "id: none\n"})
    change(root, "broken", %{".openspec.yaml" => "status: [draft\n"})
    change(root, "renamed", %{".openspec.yaml" => "status: proposed\n"})
    change(root, "weird", %{".openspec.yaml" => "status: pondering\n"})
    change(root, "worked", %{"tasks.md" => "## 1. A\n\n- [x] 1.1 Done.\n"})
    change(root, "marked", %{"tasks.md" => "## 1. A\n\n- [ ] 1.1 Rotate the key {operator: }\n"})

    output =
      assert_refusal(task(root, "gatehouse.openspec.status", []), [
        "status.missing",
        "status.unreadable",
        "status.renamed",
        "status.unknown",
        "status.draft_with_work",
        "status.operator_marker"
      ])

    assert output =~ "fix: run `mix gatehouse.openspec.status --fix`"
  end

  @tag scenario: "verification/FR-12282/S1"
  test "a metadata finding ends the status list with its fix line", %{tmp_dir: root} do
    config(root, [])
    change(root, "held", %{"tasks.md" => "## 1. A\n\n- [ ] 1.1 Rotate the key {hold: }\n"})

    output =
      assert_refusal(task(root, "gatehouse.openspec.status", ["--list"]), ["status.metadata"])

    assert output =~ "`{hold: }` with no reason"
  end

  # The rules are read from the source, so a new one is walked with the rest.
  @tag scenario: "verification/FR-12282/S2"
  test "every kind of finding of the status check has a fix line" do
    rules =
      for file <- ~w(status inferred_dependencies),
          source = File.read!(Path.expand("../../../lib/gatehouse/open_spec/#{file}.ex", __DIR__)),
          [rule] <- Regex.scan(~r/rule: "([^"]+)"/, source, capture: :all_but_first),
          uniq: true,
          do: rule

    assert "change metadata" in rules
    assert "inferred dependency" in rules

    verdicts = [:missing, {:unreadable, "why"}, :off_vocabulary, :unknown, :draft_with_work]
    keys = Enum.map(verdicts ++ rules ++ ["a new rule"], &Status.fix_key/1)

    assert Enum.uniq(keys) -- Refusal.keys() == []
    assert List.last(keys) == "status.other"
  end

  @tag scenario: "verification/FR-1102/S1"
  test "the status refusal of an agent's approval ends with its fix line", %{tmp_dir: root} do
    config(root, [])
    change(root, "own")
    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b lane))
    put(root, "openspec/changes/own/.openspec.yaml", "status: approved\n")
    commit(root, "a coder approves its own change")

    assert_refusal(task(root, "gatehouse.openspec.status", [], "agent"), [
      "status.agent_approval"
    ])
  end

  @tag scenario: "verification/FR-1102/S1"
  test "the ids refusal ends with the fix line of each collision kind", %{tmp_dir: root} do
    config(root, [])
    added = &"## ADDED Requirements\n\n### Requirement: `#{&1}` A rule\n"
    modified = &"## MODIFIED Requirements\n\n### Requirement: `#{&1}` A rule\n"

    put(root, "openspec/specs/fixture-shell/spec.md", """
    ### Requirement: `fixture-ids/FR-002` A rule

    ### Requirement: `fixture-ids/FR-003` A rule

    ### Requirement: `fixture-ids/FR-003` Another rule
    """)

    change(root, "first", %{"specs/fixture-ids/spec.md" => added.("fixture-ids/FR-001")})
    change(root, "second", %{"specs/fixture-ids/spec.md" => added.("fixture-ids/FR-001")})
    change(root, "third", %{"specs/fixture-ids/spec.md" => modified.("fixture-ids/FR-002")})

    assert_refusal(task(root, "gatehouse.openspec.ids", []), [
      "ids.claimed_twice",
      "ids.misfiled",
      "ids.duplicate_heading"
    ])
  end

  @shipped Path.expand("../../../../gatehouse/priv/githooks", __DIR__)

  # Every key the code passes to `Gatehouse.Refusal`, and every key a
  # shipped hook passes to `fix-line`, has a row. `ids.tsv`, the file the
  # id reservation keeps (`verification/FR-1105`), is a name, not a key.
  test "every refusal key in the code has a row" do
    lib = Path.wildcard(Path.expand("../../../lib/**/*.ex", __DIR__))
    hooks = @shipped |> Path.join("**/*") |> Path.wildcard() |> Enum.filter(&File.regular?/1)

    used =
      Enum.flat_map(lib, fn file ->
        Regex.scan(~r/"((?:approve|status|ids)\.(?!tsv")[a-z_]+)"/, File.read!(file),
          capture: :all_but_first
        )
      end) ++
        Enum.flat_map(hooks, fn file ->
          Regex.scan(~r/(?:"\$fixes"|fix-line"?) ([a-z_]+\.[a-z_]+)/, File.read!(file),
            capture: :all_but_first
          )
        end)

    used = used |> List.flatten() |> Enum.uniq()

    assert "approve.in_progress" in used
    assert "pre_commit.format_failed" in used
    assert used -- Refusal.keys() == []
  end
end
