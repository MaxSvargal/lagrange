defmodule Axonn.Promoted.ShareOneTunedTestDatabase.IdleDatabaseCasesTest do
  @moduledoc """
  Promoted out of `share-one-tuned-test-database` (`testing/FR-021`): a database-case module that runs no query is named
  at the end of a run, and an app over its `idle_db` ceiling is refused.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "runs a real mix test child against a probe file"
  @moduletag timeout: :timer.minutes(10)

  @app Path.expand("../../../../apps/axonn", __DIR__)

  @tag subject: "testing/FR-021/S1"
  test "only the database case that ran no query is named" do
    n = System.unique_integer([:positive])
    probe_dir = Path.join(@app, "test/promoted_probes_idle_#{n}")
    File.mkdir_p!(probe_dir)
    on_exit(fn -> File.rm_rf!(probe_dir) end)

    File.write!(Path.join(probe_dir, "busy_#{n}_test.exs"), """
    defmodule PromotedProbe.Busy#{n}Test do
      use Axonn.DataCase, async: true
      test "queries", do: Ecto.Adapters.SQL.query!(Axonn.Repo, "SELECT 1")
    end
    """)

    File.write!(Path.join(probe_dir, "idle_#{n}_test.exs"), """
    defmodule PromotedProbe.Idle#{n}Test do
      use Axonn.DataCase, async: true
      test "adds", do: assert(1 + 1 == 2)
    end
    """)

    {out, 0} =
      System.cmd("mix", ["test", probe_dir],
        cd: @app,
        env: [{"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    assert out =~ "PromotedProbe.Idle#{n}Test"
    refute out =~ "PromotedProbe.Busy#{n}Test"
  end

  @tag subject: "testing/FR-021/S2"
  @tag :tmp_dir
  test "an app over its idle_db ceiling is refused, naming the modules", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(
      Path.join(dir, "test.ceiling"),
      "hand_written 0\nunkeyed 0\nslow 0\nsync 0\nidle_db 1\n"
    )

    File.mkdir_p!(Path.join(dir, "_build/test"))

    File.write!(
      Path.join(dir, "_build/test/idle_db.tsv"),
      "A.IdleTest\ttest/a_test.exs\nB.IdleTest\ttest/b_test.exs\n"
    )

    assert {:over, findings} = Ops.ProductTests.check(dir)

    assert Enum.any?(
             findings,
             &(&1.detail =~ "idle_db 2 > 1" and &1.detail =~ "A.IdleTest" and
                 &1.detail =~ "B.IdleTest")
           )
  end
end
