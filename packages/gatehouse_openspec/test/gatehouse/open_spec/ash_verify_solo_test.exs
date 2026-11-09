defmodule Gatehouse.OpenSpec.AshVerifySoloTest do
  # protects: the solo protocol a product's task speaks: each pair runs alone in the app dir, reports through the scenario formatter, and leaves its status beside its report (verification/FR-1080)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify.Solo

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "parse splits each pair at its last =, and refuses what is not one" do
    assert Solo.parse(["/app", "/r", "/c/a=b_test.exs=fixture-shop/FR-1/S1"]) ==
             {:ok, {"/app", "/r", [{"/c/a=b_test.exs", "fixture-shop/FR-1/S1"}]}}

    assert {:error, "not a <file>=<id> pair: /c/a_test.exs"} =
             Solo.parse(["/app", "/r", "/c/a_test.exs"])

    assert {:error, "usage: " <> _} = Solo.parse(["/app", "/r"])
  end

  test "each child carries the server env, the test env and its own report" do
    pairs = [{"/c/a_test.exs", "fixture-shop/FR-1/S1"}, {"/c/b_test.exs", "fixture-shop/FR-1/S2"}]

    assert [{args0, env0, 0}, {_args1, env1, 1}] =
             Solo.children([{"DB_PORT", "5433"}], "/r", pairs)

    assert args0 == [
             "test",
             "/c/a_test.exs",
             "--formatter",
             "LagrangeTestKit.ScenarioReport",
             "--only",
             "scenario:fixture-shop/FR-1/S1"
           ]

    assert env0 == [{"DB_PORT", "5433"}, {"MIX_ENV", "test"}, {"LOOP_REPORT", "/r/0.tsv"}]
    assert {"LOOP_REPORT", "/r/1.tsv"} in env1
  end

  test "run writes each child's exit status beside its report", %{tmp_dir: tmp} do
    me = self()
    reports = Path.join(tmp, "reports")

    runner = fn args, opts ->
      send(me, {:ran, args, opts[:cd]})
      {"", if("scenario:fixture-shop/FR-1/S2" in args, do: 2, else: 0)}
    end

    assert :ok =
             Solo.run(
               [
                 "/app",
                 reports,
                 "/c/a_test.exs=fixture-shop/FR-1/S1",
                 "/c/b_test.exs=fixture-shop/FR-1/S2"
               ],
               [],
               runner
             )

    assert File.read!(Path.join(reports, "0.status")) == "0"
    assert File.read!(Path.join(reports, "1.status")) == "2"
    assert_received {:ran, ["test", "/c/a_test.exs" | _], "/app"}
    assert_received {:ran, ["test", "/c/b_test.exs" | _], "/app"}
  end
end
