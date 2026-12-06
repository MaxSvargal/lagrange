# protects: coding-loop/FR-2041 a push goes out only for a question or a block, batching every open person item
defmodule Lagrange.Loop.PushTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Event

  defp sent(dir) do
    case File.read(Path.join(dir, "on_wait.log")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      _ -> []
    end
  end

  defp push(root, args) do
    LagrangeTestKit.Shell.capture()
    Mix.Tasks.Lagrange.Loop.command(["push" | args], root: root)
    assert_received {:mix_shell, :info, [line]}
    line
  end

  defp skipped(root),
    do: Enum.filter(Ash.read!(Event), &(&1.repo_root == root and &1.kind == "push_skipped"))

  @tag scenario: "coding-loop/FR-2041/S2"
  test "coding-loop/FR-2041/S2 no question, no push", %{dir: dir} do
    root =
      repo!(dir, %{},
        config: "[on_wait: \"cat >> #{dir}/on_wait.log; echo >> #{dir}/on_wait.log\"]"
      )

    Inbox.open(root, %{
      kind: "question",
      addressee: "person",
      key: "ask:c2",
      reason: "c2 asks which name to use"
    })

    assert push(root, []) =~ "push skipped"
    assert sent(dir) == []
    assert [_] = skipped(root)

    assert push(root, ["--question", "start c3 before c2?"]) =~ "push sent"
    assert [input] = sent(dir)
    assert input["kind"] == "push"
    assert input["questions"] == ["start c3 before c2?"]
    assert input["block"] == nil
    assert [%{"key" => "ask:c2", "reason" => "c2 asks which name to use"}] = input["person"]
    assert [_] = skipped(root)
  end
end
