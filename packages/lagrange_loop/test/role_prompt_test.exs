defmodule Lagrange.Loop.RolePromptTest do
  # protects: the runner sends each role fields, not instructions: the
  # skill invocation first, then the fields in order, every stop rule and
  # the escalation rule one line, no line of know-how, at most 25 lines,
  # and the same bytes for the same inputs on every host.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.{HostProfile, Prompt, RolePrompt}

  # One pattern per field, in the order the fields render. A fixed-text
  # line no pattern matches is know-how the builder must not hold.
  @fields [
    invoke: ~r{^/\S+ \S+},
    role: ~r{^Role: (coder|planner|reviewer)$},
    change: ~r{^Change: \S+$},
    tasks: ~r{^Tasks: .+$},
    budget: ~r{^Budget: session_tokens \S+(, soft share at \d+)?(, \d+ left)?, turns \S+$},
    stop: ~r{^Stop: .+$},
    escalation: ~r{^Escalation: .+$},
    tools: ~r{^Tools: .+$},
    protocol: ~r{^Follow `lagrange-lane-protocol`\.$}
  ]

  @stop_rules %{coder: 3, planner: 3, reviewer: 2}

  defp field_of(line) do
    Enum.find_value(@fields, fn {field, pattern} -> if line =~ pattern, do: field end) ||
      flunk(
        "the line #{inspect(line)} is outside the field list #{inspect(Keyword.keys(@fields))}"
      )
  end

  defp fields_in_order!(fixed, role) do
    lines = String.split(fixed, "\n", trim: true)
    assert length(lines) <= 25, "the fixed text of #{role} is #{length(lines)} lines, over 25"
    fields = Enum.map(lines, &field_of/1)
    order = Keyword.keys(@fields)
    ranks = Enum.map(fields, fn f -> Enum.find_index(order, &(&1 == f)) end)
    assert ranks == Enum.sort(ranks), "the fields of #{role} are out of order: #{inspect(fields)}"

    assert Enum.count(fields, &(&1 == :stop)) == @stop_rules[role],
           "#{role} has #{Enum.count(fields, &(&1 == :stop))} stop lines, not #{@stop_rules[role]}"

    assert Enum.count(fields, &(&1 == :escalation)) == 1
    fields
  end

  @tag scenario: "coding-loop/FR-143/S1"
  test "a coder's first prompt opens with the skill, then the fields in order, then the handoff",
       %{
         tmp_dir: dir
       } do
    fields = %RolePrompt{
      role: :coder,
      change: "c",
      tasks: ["2.1", "2.2"],
      session_tokens: 220_000,
      soft: 176_000,
      left: 220_000,
      turns: nil,
      worktree: dir
    }

    task = %{change: "c", id: "2.1", text: "Do the thing", paths: [], apps: []}
    handoff = "## Handoff\n\nthe handoff body"

    prompt =
      Prompt.first(%{
        fixed: fields,
        skill: "openspec-apply-change",
        task: task,
        handoff: handoff,
        brief: ""
      })

    [first | _] = String.split(prompt, "\n")
    assert first == "/openspec-apply-change c 2.1"

    fixed = RolePrompt.fixed(%{fields | skill: "openspec-apply-change"})
    assert String.starts_with?(prompt, fixed)

    assert fields_in_order!(fixed, :coder) ==
             [:invoke, :role, :change, :tasks, :budget, :stop, :stop, :stop] ++
               [:escalation, :tools, :protocol]

    assert fixed =~ "Tasks: 2.1, 2.2"
    assert fixed =~ "Budget: session_tokens 220000, soft share at 176000"

    {protocol, _} = :binary.match(prompt, "Follow `lagrange-lane-protocol`.")
    {data, _} = :binary.match(prompt, "the handoff body")
    assert protocol < data
  end

  @tag scenario: "coding-loop/FR-143/S2"
  test "every role's fixed text holds only the fields, at most 25 lines" do
    for role <- [:coder, :planner, :reviewer] do
      fields = %RolePrompt{
        role: role,
        skill: "a-skill",
        change: "c",
        tasks: ["1.1"],
        session_tokens: 220_000,
        soft: 176_000,
        left: 1000,
        worktree: "/w"
      }

      fields_in_order!(RolePrompt.fixed(fields), role)
      fields_in_order!(RolePrompt.fixed(%{fields | skill: nil}), role)
    end
  end

  @tag scenario: "coding-loop/FR-143/S3"
  test "the reviewer's prompt is the same bytes under the local and the staging profile", %{
    tmp_dir: dir
  } do
    local = Path.join(dir, "local.exs")
    staging = Path.join(dir, "staging.exs")
    File.write!(local, "[name: \"local\", service: :none]")
    File.write!(staging, "[name: \"staging\", service: :systemd, lanes: 2, root: \"/srv/_loop\"]")

    checkout = Path.join(dir, "product")
    config = Lagrange.Loop.Config.validate([])

    render = fn path ->
      {:ok, profile} = HostProfile.load(checkout, %{"LAGRANGE_LOOP_HOST" => path, "HOME" => dir})

      Prompt.reviewer(
        HostProfile.on_host(profile, config),
        "lagrange-reviewer",
        "c",
        ["1.1", "1.2"],
        "## Inputs\n\nthe diff, the contract and the verdicts"
      )
    end

    assert render.(local) == render.(staging)
    assert String.starts_with?(render.(local), "/lagrange-reviewer c\n")
  end
end
