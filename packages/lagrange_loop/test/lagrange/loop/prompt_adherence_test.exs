defmodule Lagrange.Loop.PromptAdherenceTest do
  # protects: coding-loop/FR-484 a week of batching under target asks the
  # orchestrator, once, for a revision of the coder's prompt; one good day
  # keeps the item closed, and the person is never asked.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, Repo, Watch}
  alias Lagrange.Loop.Store.Event

  @now ~U[2026-11-16 03:00:00Z]
  @key "prompt-adherence:tools-per-message"

  # One coder turn on each of the 7 UTC days before `@now`, `figures` the
  # tools per message of each day, oldest first, as tool_calls over 10 messages.
  defp week!(root, figures) do
    for {tools, back} <- Enum.zip(figures, 7..1//-1) do
      at = DateTime.add(@now, -back * 86_400, :second)

      e =
        Ash.create!(
          Event,
          %{
            repo_root: root,
            change: "c",
            kind: "turn",
            data: %{
              "role" => "coder",
              "tool_calls" => round(tools * 10),
              "tool_messages" => 10
            }
          },
          action: :record
        )

      Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
    end
  end

  defp keyed(root), do: Enum.filter(Inbox.items(root), &(&1.key == @key))

  @tag scenario: "coding-loop/FR-484/S3"
  test "a week under target asks the orchestrator once", %{dir: dir} do
    root = repo!(dir, %{})
    week!(root, List.duplicate(1.1, 7))

    Watch.prompt_adherence(root, @now)
    Watch.prompt_adherence(root, DateTime.add(@now, 3600, :second))

    assert [item] = keyed(root)
    assert item.addressee == "orchestrator"
    assert item.kind == "question"

    for d <- Date.range(~D[2026-11-09], ~D[2026-11-15]),
        do: assert(item.reason =~ "#{d} 1.1")

    assert item.data["figures"] |> Map.values() == List.duplicate(1.1, 7)
    refute Enum.any?(Inbox.items(root), &(&1.addressee == "person"))
  end

  @tag scenario: "coding-loop/FR-484/S4"
  test "one good day keeps the item closed", %{dir: dir} do
    root = repo!(dir, %{})
    week!(root, [1.1, 1.1, 1.1, 1.6, 1.1, 1.1, 1.1])

    Watch.prompt_adherence(root, @now)

    assert keyed(root) == []
  end

  test "a day with no turns keeps the item closed", %{dir: dir} do
    root = repo!(dir, %{})
    week!(root, List.duplicate(1.1, 6))

    Watch.prompt_adherence(root, @now)

    assert keyed(root) == []
  end
end
