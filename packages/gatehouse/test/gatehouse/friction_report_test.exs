defmodule Gatehouse.FrictionReportTest do
  # protects: `mix gatehouse.report --friction` ranks refusal keys and failed steps over a window and counts harness refusals by pattern without quoting a session (verification/FR-1107)
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Friction

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp ago(days, minutes) do
    DateTime.utc_now()
    |> DateTime.add(-days, :day)
    |> DateTime.add(-minutes, :minute)
    |> DateTime.truncate(:second)
    |> DateTime.to_iso8601()
  end

  defp friction_row({days, source, key, branch, head}),
    do: Enum.join([ago(days, 5), source, key, branch, head, "fix for #{key}"], "\t") <> "\n"

  defp ledger_row({days, gate, step, status, head}),
    do: Enum.join([ago(days, 5), gate, step, status, "1.5", head], "\t") <> "\n"

  defp write!(root, name, rows, row) do
    path = Path.join(root, ".git/gatehouse/#{name}")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Enum.map_join(rows, row), [:append])
  end

  # Five commit-msg rows on two branches, two of them on one head; three
  # approve rows; four failed precommit/format rows among passing ones.
  defp fixture!(root) do
    repo!(root, %{"README" => "base\n"})

    write!(
      root,
      "friction.tsv",
      [
        {1, "commit-msg", "commit-msg:body-width", "a", "aaa1111"},
        {1, "commit-msg", "commit-msg:body-width", "a", "aaa1111"},
        {2, "commit-msg", "commit-msg:body-width", "a", "aaa2222"},
        {3, "commit-msg", "commit-msg:body-width", "b", "bbb1111"},
        {4, "commit-msg", "commit-msg:body-width", "b", "bbb2222"},
        {1, "approve", "Gatehouse.OpenSpec.Approve.refusal:not-draft", "a", "aaa1111"},
        {2, "approve", "Gatehouse.OpenSpec.Approve.refusal:not-draft", "b", "bbb1111"},
        {3, "approve", "Gatehouse.OpenSpec.Approve.refusal:not-draft", "c", "ccc1111"}
      ],
      &friction_row/1
    )

    write!(
      root,
      "ledger.tsv",
      [
        {1, "precommit", "format", "failed", "aaa1111"},
        {2, "precommit", "format", "failed", "aaa2222"},
        {3, "precommit", "format", "failed", "bbb1111"},
        {4, "precommit", "format", "failed", "bbb2222"},
        {1, "precommit", "format", "ok", "aaa3333"},
        {1, "precommit", "credo", "ok", "aaa3333"}
      ],
      &ledger_row/1
    )

    root
  end

  # `{key, count, branches, repeats}` of each table row, in order.
  defp table(text) do
    for [_, key, count, branches, repeats] <-
          Regex.scan(~r/^\| `([^`]+)` \| (\d+) \| (\d+|-) \| (\d+) \|/m, text),
        do: {key, String.to_integer(count), branches, String.to_integer(repeats)}
  end

  @tag subject: "verification/FR-1107/S1"
  test "causes are ranked by count with branches, repeats and fix lines", %{tmp_dir: root} do
    fixture!(root)

    text = Friction.report(root, ["--friction"], %{"precommit/format" => "run `mix format`"})

    assert table(text) == [
             {"commit-msg:body-width", 5, "2", 1},
             {"precommit/format", 4, "-", 0},
             {"Gatehouse.OpenSpec.Approve.refusal:not-draft", 3, "3", 0}
           ]

    assert text =~ "| 1 | fix for commit-msg:body-width |"
    assert text =~ "| 0 | run `mix format` |"
    refute text =~ "credo"
  end

  @tag subject: "verification/FR-1107/S2"
  test "rows older than the window count only under a longer --since", %{tmp_dir: root} do
    fixture!(root)

    write!(
      root,
      "friction.tsv",
      [
        {10, "approve", "Gatehouse.OpenSpec.Approve.refusal:not-draft", "d", "ddd1111"},
        {10, "approve", "Gatehouse.OpenSpec.Approve.refusal:not-draft", "d", "ddd2222"}
      ],
      &friction_row/1
    )

    # The file is new, so a window read from its modification time keeps every row.
    approve = fn argv ->
      root
      |> Friction.report(argv)
      |> table()
      |> List.keyfind("Gatehouse.OpenSpec.Approve.refusal:not-draft", 0)
    end

    assert {_, 3, "3", 0} = approve.(["--friction"])
    assert {_, 5, "4", 0} = approve.(["--friction", "--since", "14"])
    assert Friction.report(root, ["--friction", "--since", "14"]) =~ "last 14 days"
  end

  defp result(text, error?) do
    JSON.encode!(%{
      "type" => "user",
      "message" => %{
        "role" => "user",
        "content" => [
          %{
            "type" => "tool_result",
            "tool_use_id" => "toolu_#{System.unique_integer([:positive])}",
            "is_error" => error?,
            "content" => text
          }
        ]
      }
    })
  end

  @tag subject: "verification/FR-1107/S3"
  test "harness refusals are counted by pattern, zeros included, and no session text is printed",
       %{tmp_dir: root} do
    repo!(root, %{"README" => "base\n"})
    sessions = Path.join(root, "sessions")

    put!(
      sessions,
      "one/aardvark-session.jsonl",
      Enum.join(
        [
          result(
            "File has not been read yet. Read it first before writing to it. lib/zebra.ex",
            true
          ),
          JSON.encode!(%{
            "type" => "assistant",
            "message" => %{"content" => "File has not been read yet"}
          }),
          result("File has not been read yet: the quokka file was never read", false),
          result("Exit code 1\nzebra: command not found", true)
        ],
        "\n"
      ) <> "\n"
    )

    put!(
      sessions,
      "two/b.jsonl",
      Enum.join(
        [
          result(
            [
              %{
                "type" => "text",
                "text" => "File has not been read yet. Read it first. narwhal.ex"
              }
            ],
            true
          ),
          result("Blocked: sleep 30 waits for nothing; use a condition. ocelot", true)
        ],
        "\n"
      )
    )

    put!(sessions, "two/notes.txt", result("File has not been read yet", true))

    text = Friction.report(root, ["--friction", "--transcripts", sessions])
    [_, harness] = String.split(text, "Harness refusals", parts: 2)

    counts =
      for [_, key, count] <- Regex.scan(~r/^\| `([^`]+)` \| (\d+) \|/m, harness),
          into: %{},
          do: {key, String.to_integer(count)}

    assert counts["edit-unread"] == 2
    assert counts["sleep-blocked"] == 1

    others = Map.drop(counts, ["edit-unread", "sleep-blocked"])
    assert map_size(others) == length(Friction.harness_table()) - 2
    assert Enum.all?(others, fn {_key, count} -> count == 0 end)

    for word <- ~w(zebra quokka narwhal ocelot aardvark Exit) do
      refute text =~ word
    end
  end
end
