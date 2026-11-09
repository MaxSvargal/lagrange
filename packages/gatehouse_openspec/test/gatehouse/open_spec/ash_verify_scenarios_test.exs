defmodule Gatehouse.OpenSpec.AshVerifyScenariosTest do
  # protects: a contract scenario is graded only by tagged tests inside its change, a grouped run is split and narrowed, and a failure is confirmed alone (verification/FR-1080)
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Gatehouse.OpenSpec.AshVerify.{Scenarios, Solo}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp change(tmp, files) do
    change = Path.join(tmp, "change")

    for file <- files do
      File.mkdir_p!(Path.dirname(Path.join(change, file)))
      File.write!(Path.join(change, file), "")
    end

    change
  end

  describe "judge_run/2" do
    test "no report, an empty one, or a blank one is ungradeable, not a crash", %{tmp_dir: tmp} do
      assert {:ungradeable, "the test run wrote no report" <> _} =
               Scenarios.judge_run(Path.join(tmp, "absent.tsv"), 1)

      for {name, body} <- [{"empty", ""}, {"blank", "\n\n"}] do
        path = Path.join(tmp, name)
        File.write!(path, body)
        assert {:ungradeable, reason} = Scenarios.judge_run(path, 1)
        assert reason =~ "did not compile"
      end
    end

    test "a summary is passed, failed, or ungradeable when nothing ran", %{tmp_dir: tmp} do
      path = Path.join(tmp, "r.tsv")

      verdict = fn summary, status ->
        File.write!(path, summary <> "\n")
        Scenarios.judge_run(path, status)
      end

      assert verdict.("summary\t1\t0\t0\t0\t0\tCOMPLETE", 0) == :passed
      assert verdict.("summary\t1\t1\t0\t0\t0\tCOMPLETE", 2) == {:failed, "1 of 1 failed"}

      assert {:failed, "every test passed but the run exited 1"} =
               verdict.("summary\t1\t0\t0\t0\t0\tCOMPLETE", 1)

      assert {:ungradeable, "no test carries the tag" <> _} =
               verdict.("summary\t1\t0\t1\t0\t0\tCOMPLETE", 0)

      assert {:ungradeable, "the test report has no COMPLETE row" <> _} =
               verdict.("summary\t1\t0\t0\t0\t0", 0)
    end
  end

  describe "split_report/2" do
    @ids ["p/b/S1", "p/b/S2", "p/b/S4"]
    @tags ["p/b/S1", "p/b/S2", "-", ~s(["p/b/S1"])]
    @states ~w(passed failed excluded skipped invalid)

    defp test_row({state, tag}, n),
      do: ["test", "Probe", "test #{n}", state, "-", tag, "/c/probe_test.exs"]

    defp summary_row(rows) do
      count = fn state -> Enum.count(rows, &(Enum.at(&1, 3) == state)) end

      ["summary", length(rows)] ++
        Enum.map(~w(failed excluded skipped invalid), count) ++ ["COMPLETE"]
    end

    defp solo_verdict(tmp, rows, id) do
      own = Enum.filter(rows, &(Enum.at(&1, 5) == id))
      path = Path.join(tmp, "solo-#{System.unique_integer([:positive])}.tsv")
      File.write!(path, Enum.map_join(own ++ [summary_row(own)], &(Enum.join(&1, "\t") <> "\n")))
      Scenarios.judge_run(path, 0)
    end

    property "a scenario's verdict is judge_run of its own rows alone", %{tmp_dir: tmp} do
      check all(
              tests <- list_of({member_of(@states), member_of(@tags)}, max_length: 8),
              max_runs: 100
            ) do
        rows = tests |> Enum.with_index() |> Enum.map(fn {t, n} -> test_row(t, n) end)
        split = Scenarios.split_report(rows ++ [summary_row(rows)], @ids)

        for id <- @ids,
            do: assert(split[id] == solo_verdict(tmp, rows, id), "#{id} in #{inspect(tests)}")
      end
    end

    test "a list-valued tag and an untagged test count for no scenario" do
      rows = [test_row({"passed", ~s(["p/b/S1"])}, 1), test_row({"passed", "-"}, 2)]

      assert %{"p/b/S1" => {:ungradeable, "no test carries the tag" <> _}} =
               Scenarios.split_report(rows, ["p/b/S1"])
    end
  end

  describe "run/3" do
    test "a grouped run with no COMPLETE row narrows per file, then per scenario", %{tmp_dir: tmp} do
      change = change(tmp, ["contract/a_test.exs", "contract/b_test.exs"])
      a = Path.join(change, "contract/a_test.exs")
      b = Path.join(change, "contract/b_test.exs")

      contract = %{
        "scenarios" => [
          %{"id" => "p/b/S1", "test" => "contract/a_test.exs"},
          %{"id" => "p/b/S2", "test" => "contract/b_test.exs"},
          %{"id" => "p/b/S3", "test" => "contract/b_test.exs"},
          %{"id" => "p/b/S4", "test" => "contract/missing_test.exs"}
        ]
      }

      me = self()

      runner = fn args, opts ->
        {_, report} = List.keyfind(opts[:env], "LOOP_REPORT", 0)
        files = Enum.filter(args, &String.ends_with?(&1, ".exs"))
        send(me, {:ran, files})

        case files do
          [^a] ->
            File.write!(
              report,
              "test\tA\ttest a\tpassed\t-\tp/b/S1\t#{a}\nsummary\t1\t0\t0\t0\t0\tCOMPLETE\n"
            )

          [^a, ^b] ->
            File.write!(report, "test\tA\ttest a\tpassed\t-\tp/b/S1\t#{a}\n")

          [^b] ->
            File.write!(report, "")
        end

        {"", if(files == [a], do: 0, else: 1)}
      end

      {verdicts, _} = Scenarios.run(change, contract, runner: runner, root: tmp)

      assert verdicts["p/b/S1"] == :passed
      assert {:ungradeable, "the test run wrote an empty report" <> _} = verdicts["p/b/S2"]
      assert {:ungradeable, "the test run wrote an empty report" <> _} = verdicts["p/b/S3"]
      assert verdicts["p/b/S4"] == {:ungradeable, "contract/missing_test.exs does not exist"}

      for files <- [[a, b], [a], [b], [b], [b]], do: assert_received({:ran, ^files})
      refute_received {:ran, _}
    end

    @tag scenario: "verification/FR-1080/S1"
    test "a test path outside the change is ungradeable and never run", %{tmp_dir: tmp} do
      change = change(tmp, ["contract/a_test.exs"])
      File.mkdir_p!(Path.join(tmp, "shop/test"))
      File.write!(Path.join(tmp, "shop/test/item_test.exs"), "")
      rel = "../shop/test/item_test.exs"
      me = self()

      {verdicts, _} =
        Scenarios.run(change, %{"scenarios" => [%{"id" => "p/b/S1", "test" => rel}]},
          runner: fn args, _ ->
            send(me, {:ran, args})
            {"", 0}
          end,
          root: tmp
        )

      assert verdicts["p/b/S1"] == {:ungradeable, "#{rel} is outside #{change}"}
      refute_received {:ran, _}
    end

    @tag scenario: "verification/FR-1080/S2"
    test "a scenario no test carries the tag of is ungradeable, not passed", %{tmp_dir: tmp} do
      change = change(tmp, ["contract/a_test.exs"])

      runner = fn _args, opts ->
        {_, report} = List.keyfind(opts[:env], "LOOP_REPORT", 0)

        File.write!(
          report,
          "test\tA\ttest a\texcluded\t-\t-\t-\nsummary\t1\t0\t1\t0\t0\tCOMPLETE\n"
        )

        {"", 0}
      end

      {verdicts, _} =
        Scenarios.run(
          change,
          %{"scenarios" => [%{"id" => "p/b/S1", "test" => "contract/a_test.exs"}]},
          runner: runner,
          root: tmp
        )

      assert {:ungradeable, "no test carries the tag for this scenario"} = verdicts["p/b/S1"]
    end

    @tag scenario: "verification/FR-1077/S1"
    test "an app is found under the trees and runs in its own dir with the root's deps", %{
      tmp_dir: tmp
    } do
      change = change(tmp, ["contract/a_test.exs"])
      for dir <- ["packages/catalog", "apps/shop", "deps"], do: File.mkdir_p!(Path.join(tmp, dir))

      contract = %{
        "scenarios" => [
          %{"id" => "p/package/S1", "test" => "contract/a_test.exs", "app" => "catalog"},
          %{"id" => "p/default/S1", "test" => "contract/a_test.exs"},
          %{"id" => "p/none/S1", "test" => "contract/a_test.exs", "app" => "nope"}
        ]
      }

      me = self()

      runner = fn _args, opts ->
        send(me, {:ran, opts[:cd], opts[:env]})
        {"", 0}
      end

      {verdicts, _} =
        Scenarios.run(change, contract,
          runner: runner,
          root: tmp,
          trees: ["packages", "apps"],
          app: "shop"
        )

      deps = Path.expand(Path.join(tmp, "deps"))

      for dir <- ["packages/catalog", "apps/shop"] do
        cd = Path.join(tmp, dir)
        assert_received {:ran, ^cd, env}
        assert {"MIX_DEPS_PATH", ^deps} = List.keyfind(env, "MIX_DEPS_PATH", 0)
      end

      assert verdicts["p/none/S1"] == {:ungradeable, "no app nope under packages, apps"}
    end

    @tag scenario: "verification/FR-1077/S2"
    test "with no app set, a scenario naming none runs in the root", %{tmp_dir: tmp} do
      change = change(tmp, ["contract/a_test.exs"])
      me = self()

      Scenarios.run(
        change,
        %{"scenarios" => [%{"id" => "p/b/S1", "test" => "contract/a_test.exs"}]},
        runner: fn _args, opts ->
          send(me, {:ran, opts[:cd], opts[:env]})
          {"", 0}
        end,
        root: tmp
      )

      assert_received {:ran, ^tmp, env}
      refute List.keyfind(env, "MIX_DEPS_PATH", 0)
    end
  end

  describe "failure isolation" do
    defp isolation_fixture(tmp, count, solo_task \\ nil) do
      change = change(tmp, ["contract/a_test.exs"])
      file = Path.join(change, "contract/a_test.exs")
      ids = for n <- 1..count, do: "p/b/S#{n}"
      contract = %{"scenarios" => Enum.map(ids, &%{"id" => &1, "test" => "contract/a_test.exs"})}
      me = self()

      report = fn path, only, state ->
        rows = Enum.map(only, &"test\tA\ttest #{&1}\t#{state}\t-\t#{&1}\t#{file}\n")
        failed = if state == "failed", do: length(only), else: 0
        File.write!(path, [rows, "summary\t#{length(only)}\t#{failed}\t0\t0\t0\tCOMPLETE\n"])
        if failed > 0, do: 2, else: 0
      end

      runner = fn
        ["shop.solo", _app_dir, dir | pairs], _opts ->
          send(me, {:solo, length(pairs)})

          Solo.run([".", dir | pairs], [], fn ["test", _file, _, _, "--only", "scenario:" <> id],
                                              opts ->
            {_, path} = List.keyfind(opts[:env], "LOOP_REPORT", 0)
            send(me, {:ran, [id]})
            {"", report.(path, [id], "passed")}
          end)

          {"", 0}

        args, opts ->
          {_, path} = List.keyfind(opts[:env], "LOOP_REPORT", 0)
          only = for "scenario:" <> id <- args, do: id
          send(me, {:ran, only})
          {"", report.(path, only, if(length(only) > 1, do: "failed", else: "passed"))}
      end

      {change, contract, ids, [runner: runner, root: tmp, solo_task: solo_task]}
    end

    @tag scenario: "verification/FR-1080/S3"
    test "a scenario that fails only beside the others is passed and listed", %{tmp_dir: tmp} do
      for solo_task <- [nil, "shop.solo"] do
        {change, contract, [a, b], opts} = isolation_fixture(tmp, 2, solo_task)

        assert {%{^a => :passed, ^b => :passed}, %{order_dependent: [^a, ^b], unconfirmed: []}} =
                 Scenarios.run(change, contract, opts)

        if solo_task, do: assert_received({:solo, 2}), else: refute_received({:solo, _})

        assert {%{^a => {:failed, _}, ^b => {:failed, _}}, %{order_dependent: []}} =
                 Scenarios.run(change, contract, [isolate: "none"] ++ opts)
      end
    end

    test "--isolate regressions re-runs alone only what passed last time", %{tmp_dir: tmp} do
      {change, contract, [a, b], opts} = isolation_fixture(tmp, 2)

      assert {%{^a => :passed, ^b => {:failed, _}}, %{order_dependent: [^a]}} =
               Scenarios.run(
                 change,
                 contract,
                 [isolate: "regressions", previous_passed: [a]] ++ opts
               )

      assert_received {:ran, [^a, ^b]}
      assert_received {:ran, [^a]}
      refute_received {:ran, _}
    end

    test "past --isolate-limit a failure is unconfirmed and stays failed", %{tmp_dir: tmp} do
      {change, contract, ids, opts} = isolation_fixture(tmp, 6)
      last = List.last(ids)

      {verdicts, isolation} =
        Scenarios.run(
          change,
          contract,
          [isolate: "regressions", isolate_limit: 5, previous_passed: ids] ++ opts
        )

      assert isolation.unconfirmed == [last]
      assert length(isolation.order_dependent) == 5
      assert {:failed, "1 of 1 failed; failed beside the other scenarios" <> _} = verdicts[last]
    end
  end

  test "apps run side by side only when the product allows it and there are two" do
    groups = %{"apps/shop" => [{"a", "S1"}], "apps/shop_web" => [{"b", "S2"}]}

    assert Scenarios.plan(groups, true) == :parallel
    assert Scenarios.plan(groups, false) == :serial
    assert Scenarios.plan(Map.take(groups, ["apps/shop"]), true) == :serial
  end
end
