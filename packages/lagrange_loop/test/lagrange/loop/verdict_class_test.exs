defmodule Lagrange.Loop.VerdictClassTest do
  # protects: coding-loop/FR-354 every red or lost row of the host's verdict
  # stream gets one `classified` row: `load` only for a first run whose
  # failures are all timeouts above the host's turns, `env` for a missing
  # input, `code` for a second red, an assertion and anything unreadable.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{VerdictClass, Verdicts}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp row(id, fields) do
    [gate, commit, _run] = String.split(id, ":")

    Map.merge(
      %{
        "row" => "verdict",
        "id" => id,
        "run" => id,
        "repo" => "demo",
        "gate" => gate,
        "commit" => commit,
        "status" => "red",
        "failed" => [],
        "exit" => 1,
        "log" => "/logs/#{commit}.log",
        "ended_at" => "2026-11-13T03:00:00Z",
        "load" => 2.0,
        "turns" => 32,
        "rerun_of" => ""
      },
      fields
    )
  end

  defp report(dir, name, failures) do
    path = Path.join(dir, name <> ".json")
    File.write!(path, JSON.encode!(%{"gate" => "prepush", "failures" => failures}))
    path
  end

  defp timeouts(n, step \\ "affected") do
    for i <- 1..n,
        do: %{
          "step" => step,
          "test" => "test/a_test.exs:#{i}",
          "class" => "fail",
          "message" => "** (ExUnit.TimeoutError) test timed out after 60000ms"
        }
  end

  defp stream(dir, rows) do
    path = Path.join(dir, "stream.jsonl")
    for r <- rows, do: :ok = Verdicts.append(path, r)
    path
  end

  defp classified(path), do: path |> Verdicts.read() |> Enum.filter(&(&1["row"] == "classified"))

  @tag scenario: "coding-loop/FR-354/S1"
  test "a first red whose only failures are six timeouts at load 63 over 32 turns is load",
       %{tmp_dir: dir} do
    failures = report(dir, "c1", timeouts(6))

    path =
      stream(dir, [
        row("prepush:c1:r1", %{"failed" => ["affected"], "load" => 63.0, "failures" => failures})
      ])

    assert [%{"class" => "load", "of" => "prepush:c1:r1"} = c] = VerdictClass.classify_new(path)
    assert c["evidence"] =~ "6 timeouts"
    assert c["evidence"] =~ "load 63.0 over 32 turns"
    assert classified(path) == [c]

    # A second pass appends nothing more.
    assert VerdictClass.classify_new(path) == []
    assert length(classified(path)) == 1
  end

  @tag scenario: "coding-loop/FR-354/S2"
  test "a browser tier that exited for a missing Playwright browser is env naming the browser",
       %{tmp_dir: dir} do
    failures =
      report(dir, "c2", [
        %{
          "step" => "browser",
          "class" => "environment",
          "evidence" => "the Playwright browser chromium is not installed",
          "repair" => "mix lagrange_browser.install",
          "message" => "browser tier refused"
        }
      ])

    path =
      stream(dir, [
        row("prepush:c2:r1", %{"failed" => ["browser"], "exit" => 75, "failures" => failures})
      ])

    assert [%{"class" => "env", "evidence" => evidence}] = VerdictClass.classify_new(path)
    assert evidence =~ "Playwright browser chromium is not installed"
    assert evidence =~ "mix lagrange_browser.install"
  end

  @tag scenario: "coding-loop/FR-354/S3"
  test "the rerun of a load red that is red again with the same timeouts is code",
       %{tmp_dir: dir} do
    failures = report(dir, "c3", timeouts(6))
    first = %{"failed" => ["affected"], "load" => 63.0, "failures" => failures}

    path =
      stream(dir, [
        row("prepush:c3:r1", first),
        row("prepush:c3:r2", Map.put(first, "ended_at", "2026-11-13T03:30:00Z"))
      ])

    assert [%{"class" => "load"}, %{"class" => "code", "of" => "prepush:c3:r2"}] =
             VerdictClass.classify_new(path)
  end

  @tag scenario: "coding-loop/FR-354/S3"
  test "a red row marked as the rerun of another is code even with no earlier row in the stream",
       %{tmp_dir: dir} do
    failures = report(dir, "c3b", timeouts(6))

    path =
      stream(dir, [
        row("prepush:c3b:r2", %{
          "failed" => ["affected"],
          "load" => 63.0,
          "failures" => failures,
          "rerun_of" => "prepush:c3b:r1"
        })
      ])

    assert [%{"class" => "code"}] = VerdictClass.classify_new(path)
  end

  @tag scenario: "coding-loop/FR-354/S4"
  test "an assertion in affected at load 2 is code, though another step timed out",
       %{tmp_dir: dir} do
    failures =
      report(
        dir,
        "c4",
        [
          %{
            "step" => "affected",
            "test" => "test/b_test.exs:9",
            "class" => "fail",
            "message" => "Assertion with == failed"
          }
        ] ++ timeouts(1, "canary")
      )

    path =
      stream(dir, [
        row("prepush:c4:r1", %{"failed" => ["affected", "canary"], "failures" => failures})
      ])

    assert [%{"class" => "code", "evidence" => evidence}] = VerdictClass.classify_new(path)
    assert evidence =~ "affected"
  end

  @tag scenario: "coding-loop/FR-354/S4"
  test "timeouts alone at load 2 are code: the load bound holds", %{tmp_dir: dir} do
    failures = report(dir, "c5", timeouts(3))

    path =
      stream(dir, [row("prepush:c5:r1", %{"failed" => ["affected"], "failures" => failures})])

    assert [%{"class" => "code"}] = VerdictClass.classify_new(path)
  end

  test "a run whose failures cannot be read is code, and a lost row is lost", %{tmp_dir: dir} do
    path =
      stream(dir, [
        row("prepush:c6:r1", %{"failed" => ["affected"], "load" => 63.0}),
        row("prepush:c7:r1", %{"status" => "lost", "exit" => nil, "boot" => "b2"}),
        row("prepush:c8:r1", %{"status" => "green", "exit" => 0})
      ])

    assert [%{"class" => "code"}, %{"class" => "lost", "evidence" => lost}] =
             VerdictClass.classify_new(path)

    assert lost =~ "boot b2"
  end
end
