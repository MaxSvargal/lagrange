# protects: coding-loop/FR-2042 a repeated directive opens an item naming its owner change
defmodule Lagrange.Loop.DirectiveTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Orchestrator}

  @owner "keep-checks-advisory"

  defp tasks_text do
    ticked = for n <- 1..3, do: "- [x] 1.#{n} Done step #{n}\n"
    open = for n <- 4..7, do: "- [ ] 1.#{n} Open step #{n}\n"
    "## 1. Work\n\n" <> Enum.join(ticked ++ open)
  end

  defp directive(root, args) do
    LagrangeTestKit.Shell.capture()
    Mix.Tasks.Lagrange.Loop.command(["directive" | args], root: root)
    assert_received {:mix_shell, :info, [line]}
    line
  end

  @tag scenario: "coding-loop/FR-2042/S1"
  test "coding-loop/FR-2042/S1 the same directive arrives again", %{dir: dir} do
    root = repo!(dir, %{@owner => planned("status: in-progress\n", %{tasks: tasks_text()})})
    done = ["--owner", @owner, "--done", "no gate blocks a commit"]

    directive(root, ["add", "advisory-checks", "checks never block development" | done])
    line = directive(root, ["add", "advisory", "Checks  never block\ndevelopment" | done])

    assert [entry] = Orchestrator.list(root, kind: "directive")
    assert entry.key == "advisory-checks"
    assert entry.state == "open"
    assert entry.data["owner"] == @owner
    assert entry.data["repeats"] == 2

    assert [item] = Enum.filter(Inbox.items(root), &(&1.key == "directive:advisory-checks"))
    assert item.addressee == "orchestrator"

    assert item.reason ==
             "directive repeated: 2 times, owner #{@owner}, in-progress 3/7"

    assert line =~ item.reason

    assert_raise Mix.Error, ~r/no-such-change/, fn ->
      directive(root, ["add", "other", "ship daily", "--owner", "no-such-change", "--done", "x"])
    end

    assert [_] = Orchestrator.list(root, kind: "directive")
  end

  test "--again raises the count by key; done closes it; list prints it", %{dir: dir} do
    root = repo!(dir, %{@owner => planned("status: in-progress\n", %{tasks: tasks_text()})})

    directive(root, ["add", "k", "keep the base green", "--owner", @owner, "--done", "green"])
    directive(root, ["add", "--again", "k"])
    directive(root, ["add", "--again", "k"])

    assert [%{data: %{"repeats" => 3}}] = Orchestrator.list(root, kind: "directive")
    assert directive(root, ["list"]) =~ "keep the base green"

    directive(root, ["done", "k"])
    assert [%{state: "done"}] = Orchestrator.list(root, kind: "directive")
  end
end
