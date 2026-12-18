defmodule Gatehouse.FrictionChecksTest do
  # protects: verification/FR-9191 the friction report survives a gates module without steps/1 and lists per check its refusals, minutes lost and real catches over 14 days
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  alias Gatehouse.{Config, Friction}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp head(root), do: root |> git!(["rev-parse", "HEAD"]) |> String.trim()

  defp row(days, key, status, seconds, head) do
    at = DateTime.utc_now() |> DateTime.add(-days, :day) |> DateTime.truncate(:second)
    [gate, step] = String.split(key, "/")
    Enum.join([DateTime.to_iso8601(at), gate, step, status, seconds, head], "\t") <> "\n"
  end

  @tag scenario: "verification/FR-9191/S1"
  test "a refusal fixed in code is a real catch, one fixed in the check's own file is not, " <>
         "and rows past 14 days are not counted",
       %{tmp_dir: root} do
    repo!(root, %{"lib/a.ex" => "a\n", "ops/ceiling.tsv" => "1\n"})
    red = head(root)
    put!(root, "lib/a.ex", "b\n")
    code_fix = root |> commit!("fix code") |> head()
    put!(root, "ops/ceiling.tsv", "2\n")
    file_fix = root |> commit!("raise ceiling") |> head()

    put!(
      root,
      ".git/gatehouse/ledger.tsv",
      Enum.join([
        row(20, "precommit/credo", "failed", "600", red),
        row(3, "precommit/credo", "failed", "90", red),
        row(2, "precommit/credo", "ok", "10", code_fix),
        row(2, "precommit/ceilings", "failed", "30", code_fix),
        row(1, "precommit/ceilings", "ok", "5", file_fix),
        row(1, "precommit/format", "ok", "5", file_fix)
      ])
    )

    [_, checks] =
      root |> Friction.report(["--friction"]) |> String.split("Per check over the last 14 days")

    assert checks =~ "| `precommit/credo` | 1 | 1.5 | 1 |"
    assert checks =~ "| `precommit/ceilings` | 1 | 0.5 | 0 |"
    refute checks =~ "format"
  end

  defmodule NoSteps do
    @moduledoc false
  end

  @tag scenario: "verification/FR-9191/S2"
  test "a gates module without steps/1 does not crash the report", %{tmp_dir: root} do
    repo!(root, %{"README" => "x\n"})
    Config.put_scoped(:root, root)
    Mix.shell(Mix.Shell.Process)

    Gatehouse.Report.main(["--friction"], gates: NoSteps)

    assert_received {:mix_shell, :info, [text]}
    assert text =~ "Per check over the last 14 days"
  end
end
