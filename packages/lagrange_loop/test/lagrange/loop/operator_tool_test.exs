# protects: coding-loop/FR-2043 a tool's direction runs only under the operator's grants; the rest goes to the person
defmodule Lagrange.Loop.OperatorToolTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Inbox}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  defp recorded(root),
    do: Event |> Ash.Query.filter(repo_root == ^root) |> Ash.read!()

  @tag scenario: "coding-loop/FR-2043/S2"
  test "coding-loop/FR-2043/S2 a tool asks for what no grant covers", %{dir: dir} do
    root = repo!(dir, %{})
    policy = Path.join(dir, "steward.exs")

    File.write!(policy, """
    [
      allow: [
        [
          id: "deploy-anywhere",
          action: :deploy,
          repo: "#{HealthPass.repository(root)}",
          trigger: [row: "direction", target: "production"]
        ]
      ]
    ]
    """)

    LagrangeTestKit.Shell.capture()

    Mix.Tasks.Lagrange.Loop.command(
      ~w(direction send --decision) ++
        [
          "deploy the base to production",
          "--reason",
          "the base is green",
          "--done",
          "production serves the base",
          "--evidence",
          "the deploy record",
          "--metric",
          "deploys_per_day",
          "--act",
          "deploy:production",
          "--tool",
          "strategist",
          "--operator",
          "ann",
          "--policy",
          policy
        ],
      root: root
    )

    assert_received {:mix_shell, :info, [line]}
    assert line =~ "direction:1 refused: no grant"

    assert [%{kind: "direction_closed", data: data}] = recorded(root)
    assert data["outcome"] == "refused"
    assert data["reason"] == "no grant"

    assert [item] = Inbox.items(root)
    assert item.key == "direction_ungranted:1"
    assert item.addressee == "person"
    assert item.reason =~ "strategist recommends for ann"
    assert item.reason =~ "deploy the base to production"
    assert item.data["tool"] == "strategist"
  end
end
