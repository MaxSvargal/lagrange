defmodule Gatehouse.OpenSpec.ReadyTest do
  # protects: a change's open tasks are read against a tree before any turn, and approval reports what that finds (verification/FR-1178)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Approve, Ready}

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

  defp tasks(lines),
    do: "## 1. Work\n\n" <> Enum.map_join(lines, "\n", &("- [ ] " <> &1)) <> "\n"

  defp repo(root, changes) do
    config(root, [])
    for {id, files} <- changes, do: change(root, id, files)
    put(root, "packages/p/lib/mix/tasks/p.real.ex", "defmodule Mix.Tasks.P.Real do\nend\n")

    put(
      root,
      "mix.exs",
      "def aliases, do: [precommit: [\"format\"], \"p.alias\": [\"test\"]]\n"
    )

    git_init(root)
    commit(root, "fixture")
  end

  defp found(root, id, kind), do: for(%{kind: ^kind} = f <- Ready.change(root, id), do: f)

  @tag scenario: "verification/FR-1178/S1"
  test "verification/FR-1178/S1 a Mix task the tree does not define is an error naming it", %{
    tmp_dir: root
  } do
    line =
      "1.1 Count it. Verify `mix gatehouse.flake x --load 2` passes. Fault-injection plan: none"

    repo(root, %{"c" => %{"tasks.md" => tasks([line])}})

    assert [%{task: "1.1", level: :error, message: message}] = found(root, "c", :mix_task)
    assert message =~ "gatehouse.flake"
  end

  @tag scenario: "verification/FR-1178/S2"
  test "verification/FR-1178/S2 a defined, built-in, alias or self-created task is no finding", %{
    tmp_dir: root
  } do
    lines = [
      "1.1 Verify `mix p.real` and `mix test` and `mix precommit` and `mix p.alias`.",
      "1.2 Add `mix p.new` as a task. Verify it.",
      "1.3 Run it. Verify `mix p.new --fast` passes."
    ]

    repo(root, %{"c" => %{"tasks.md" => tasks(lines)}})

    assert found(root, "c", :mix_task) == []
  end

  @tag scenario: "verification/FR-1178/S2"
  test "verification/FR-1178/S2 text outside a Verify step is not read, and a tree git cannot read has none",
       %{tmp_dir: root} do
    repo(root, %{
      "c" => %{"tasks.md" => tasks(["1.1 Replace `mix old.thing` by hand. Verify it."])}
    })

    assert found(root, "c", :mix_task) == []

    parsed = Gatehouse.OpenSpec.Tasks.parse(tasks(["1.1 Verify `mix nope.nope`."]))
    unreadable = Ready.tasks(Path.join(root, "missing"), "c", parsed)
    assert Enum.map(unreadable, & &1.kind) == [:estimate]
  end

  @tag scenario: "verification/FR-1178/S3"
  test "verification/FR-1178/S3 a task that waits for an open change and an open dependency are errors",
       %{tmp_dir: root} do
    repo(root, %{
      "c" => %{"tasks.md" => tasks(["1.1 After `x` lands, wire it in"])},
      "x" => %{"tasks.md" => tasks(["1.1 Other"])}
    })

    put(root, "openspec/changes/c/.openspec.yaml", "status: draft\ndepends_on: [y]\n")
    put(root, "openspec/changes/y/.openspec.yaml", "status: draft\n")
    put(root, "openspec/changes/y/tasks.md", tasks(["1.1 Its own work"]))

    assert [%{task: "1.1", level: :error, message: waits}] = found(root, "c", :waits)
    assert waits =~ "x"
    assert [%{task: nil, level: :error, message: depends}] = found(root, "c", :depends)
    assert depends =~ "y"

    put(root, "openspec/changes/x/tasks.md", "## 1. Work\n\n- [x] 1.1 Other\n")
    assert found(root, "c", :waits) == []

    File.rm_rf!(Path.join(root, "openspec/changes/x"))
    assert found(root, "c", :waits) == []
  end

  @tag scenario: "verification/FR-1178/S4"
  test "verification/FR-1178/S4 a task without a token estimate is a warning, a sized one is not",
       %{tmp_dir: root} do
    repo(root, %{"c" => %{"tasks.md" => tasks(["1.1 Plain", "1.2 Sized {tokens: 20000}"])}})

    assert [%{task: "1.1", level: :warning, kind: :estimate}] = Ready.change(root, "c")
  end

  @tag scenario: "verification/FR-1178/S5"
  test "verification/FR-1178/S5 approval carries the findings and still approves", %{
    tmp_dir: root
  } do
    line = "1.1 Build. Verify `mix gatehouse.flake` passes. {tokens: 1000}"

    repo(root, %{
      "c" => %{
        "proposal.md" => @proposal,
        "specs/verification/spec.md" => @spec_delta,
        "tasks.md" => tasks([line])
      }
    })

    run =
      ~s|File.cd!(System.fetch_env!("FIXTURE_ROOT")); | <>
        ~s|Mix.Task.run("gatehouse.openspec.approve", ["c", "--check"])|

    {out, 0} =
      System.cmd("mix", ["run", "--no-start", "--no-compile", "--no-deps-check", "-e", run],
        cd: Path.expand("../../..", __DIR__),
        env: [{"GATEHOUSE_ACTOR", "person"}, {"FIXTURE_ROOT", root}, {"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    assert out =~ "would approve c"
    assert out =~ "c 1.1"
    assert out =~ "gatehouse.flake"

    assert {:ok, %{approved: ["c"], ready: [%{task: "1.1", kind: :mix_task, message: message}]}} =
             Approve.approve(root, ["c"], actor: :person)

    assert message =~ "gatehouse.flake"
  end
end
