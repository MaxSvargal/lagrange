defmodule Gatehouse.Tests.QuarantineTest do
  # protects: quarantine tags are owned, dated, capped and run in a lane that never fails; an archived owner is refused and each new tag is one quarantined event; a quarantined test is releasable after 10 passing runs since its last failure (testing/FR-050, testing/FR-1084)
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.Tests.Quarantine
  alias Gatehouse.Tests.Store

  @today ~D[2026-10-20]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, name, body) do
    path = Path.join([dir, "test", name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp quarantined(name, tag, test) do
    """
    defmodule #{name} do
      use ExUnit.Case, async: true

      #{tag}
      test "#{test}" do
        assert true
      end
    end
    """
  end

  describe "a quarantined flip does not block a push" do
    @describetag subject: "testing/FR-050/S1"

    test "the quarantine tag is in the blocking lanes' exclusions" do
      assert :quarantine in Quarantine.exclude()
    end

    @tag subject: "testing/FR-050/S1/report-only-lane-runs-test-prints"
    test "the report-only lane runs the test, prints it, and never fails", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "mix.exs"), """
      defmodule Flip.MixProject do
        use Mix.Project
        def project, do: [app: :flip, version: "0.1.0", deps: []]
      end
      """)

      put(dir, "test_helper.exs", "ExUnit.start(exclude: [:quarantine])\n")

      put(dir, "flip_test.exs", """
      defmodule FlipTest do
        use ExUnit.Case, async: true

        #{"@tag"} quarantine: {"max", ~D[2026-10-20]}
        test "flips under one seed" do
          assert false
        end

        test "stays steady" do
          assert true
        end
      end
      """)

      excludes = Enum.flat_map(Quarantine.exclude(), &["--exclude", to_string(&1)])
      env = [{"MIX_ENV", "test"}]

      assert {_blocking, 0} =
               System.cmd("mix", ["test" | excludes], cd: dir, env: env, stderr_to_stdout: true)

      printed = capture_io(fn -> assert {:warned, "flips" <> _} = Quarantine.report([dir]) end)

      assert printed =~ "flips under one seed"
      assert printed =~ "max"
      assert printed =~ "2026-10-20"
      assert printed =~ "failed"
    end
  end

  describe "an old or ownerless tag is refused" do
    @describetag subject: "testing/FR-050/S2"

    test "each is named with what it lacks", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "test.ceiling"), "quarantine 3\n")

      put(
        dir,
        "old_test.exs",
        quarantined("OldTest", ~S|@tag quarantine: {"max", ~D[2026-10-05]}|, "an old flip")
      )

      put(
        dir,
        "ownerless_test.exs",
        quarantined("OwnerlessTest", "@tag quarantine: true", "an ownerless flip")
      )

      put(
        dir,
        "fresh_test.exs",
        quarantined("FreshTest", ~S|@tag quarantine: {"max", ~D[2026-10-19]}|, "a fresh flip")
      )

      assert {:over, findings} = Quarantine.check(dir, today: @today)
      details = Enum.map(findings, & &1.detail)

      assert Enum.any?(details, &(&1 =~ "an old flip" and &1 =~ "15 days"))
      assert Enum.any?(details, &(&1 =~ "an ownerless flip" and &1 =~ "owner"))
      refute Enum.any?(details, &(&1 =~ "a fresh flip"))
    end

    @tag subject: "testing/FR-050/S2/tag-test-push-also-changed-refused"
    test "a tag on a test the push also changed is refused", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "test.ceiling"), "quarantine 1\n")

      put(
        dir,
        "moved_test.exs",
        quarantined(
          "MovedTest",
          ~S|@tag quarantine: {"max", ~D[2026-10-20]}|,
          "a flip that was also edited"
        )
      )

      tag_only = %{"test/moved_test.exs" => MapSet.new([4])}
      body = %{"test/moved_test.exs" => MapSet.new([4, 6])}

      assert {:ok, []} = Quarantine.check(dir, today: @today, changed: tag_only)
      assert {:over, findings} = Quarantine.check(dir, today: @today, changed: body)

      assert Enum.any?(
               findings,
               &(&1.detail =~ "a flip that was also edited" and &1.detail =~ "changed")
             )
    end
  end

  describe "the count is capped" do
    @describetag subject: "testing/FR-050/S3"

    test "one more quarantined test than the row fails, naming app, row and both counts", %{
      tmp_dir: dir
    } do
      File.write!(Path.join(dir, "test.ceiling"), "quarantine 1\n")
      tag = ~S|@tag quarantine: {"max", ~D[2026-10-20]}|

      put(dir, "a_test.exs", quarantined("ATest", tag, "first"))
      assert {:ok, []} = Quarantine.check(dir, today: @today)

      put(dir, "b_test.exs", quarantined("BTest", tag, "second"))
      assert {:over, findings} = Quarantine.check(dir, today: @today)

      assert Enum.any?(findings, fn finding ->
               finding.detail =~ "quarantine 2 > 1" and finding.detail =~ Path.basename(dir)
             end)
    end

    @tag subject: "testing/FR-050/S3/module-tag-counts-each-test-covers"
    test "a module tag counts each test it covers", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "test.ceiling"), "quarantine 1\n")

      put(dir, "module_test.exs", """
      defmodule ModuleTest do
        use ExUnit.Case, async: true
        #{"@moduletag"} quarantine: {"max", ~D[2026-10-20]}

        test "one", do: assert(true)
        test "two", do: assert(true)
      end
      """)

      assert {:over, findings} = Quarantine.check(dir, today: @today)
      assert Enum.any?(findings, &(&1.detail =~ "quarantine 2 > 1"))
    end

    @tag subject: "testing/FR-050/S3/no-row-at-all-ceiling-zero"
    test "no row at all is a ceiling of zero", %{tmp_dir: dir} do
      put(
        dir,
        "a_test.exs",
        quarantined("ATest", ~S|@tag quarantine: {"max", ~D[2026-10-20]}|, "first")
      )

      assert {:over, findings} = Quarantine.check(dir, today: @today)
      assert Enum.any?(findings, &(&1.detail =~ "quarantine 1 > no row"))
    end
  end

  describe "the product says what a count over the row does" do
    defp project(dir, tests) do
      File.write!(Path.join(dir, ".gatehouse.exs"), inspect(tests: tests))
      File.write!(Path.join(dir, "test.ceiling"), "quarantine 0\n")
      tag = "@tag quarantine: {\"max\", ~D[#{Date.utc_today()}]}"
      put(dir, "flip_test.exs", quarantined("FlipTest", tag, "a flip"))
      Quarantine.main(dir)
    end

    @tag scenario: "testing/FR-12289/S1"
    test "`:fail` fails the step and names the test", %{tmp_dir: dir} do
      assert {[line], []} = project(dir, quarantine_ceiling: :fail)
      assert line =~ "quarantine 1 > 0"
      assert line =~ "a flip"
    end

    @tag scenario: "testing/FR-12289/S2"
    test "without the setting it is reported", %{tmp_dir: dir} do
      assert {[], [line]} = project(dir, [])
      assert line =~ "quarantine 1 > 0"
    end

    @tag scenario: "testing/FR-12289/S3"
    test "another value is refused, and the setting changes no test's key", %{tmp_dir: dir} do
      assert_raise ArgumentError, ~r/quarantine_ceiling/, fn ->
        project(dir, quarantine_ceiling: :warn)
      end

      build = &Gatehouse.Tests.Settings.build(dir, &1).digest
      assert build.(quarantine_ceiling: :fail) == build.([])
    end
  end

  describe "each test has a duration" do
    @describetag subject: "testing/FR-050/S4"

    test "the store holds the file's time and each of its three tests' times", %{tmp_dir: dir} do
      store = Path.join(dir, "shop-test-passes")
      run = Path.join(dir, "run.etf")
      file = Path.join(dir, "test/three_test.exs")

      File.write!(
        run,
        :erlang.term_to_binary(%{
          root: dir,
          store: store,
          misses: Path.join(dir, "misses"),
          keys: %{}
        })
      )

      {:ok, recorder} = GenServer.start_link(Gatehouse.Tests.Recorder, run: run)
      module = Shop.Three

      GenServer.cast(recorder, {:module_started, %ExUnit.TestModule{name: module, file: file}})

      for {name, micros} <- [{:"test one", 3_000}, {:"test two", 5_000}, {:"test three", 7_000}] do
        test = %ExUnit.Test{
          name: name,
          module: module,
          tags: %{file: file},
          state: nil,
          time: micros
        }

        GenServer.cast(recorder, {:test_finished, test})
      end

      GenServer.cast(
        recorder,
        {:module_finished, %ExUnit.TestModule{name: module, file: file, state: nil}}
      )

      GenServer.cast(recorder, {:suite_finished, %{}})
      GenServer.stop(recorder)

      assert Map.has_key?(
               Store.durations(store, :plain),
               "test/three_test.exs"
             )

      times = Store.test_durations(store)

      assert map_size(times) == 3
      assert Enum.sort(Map.values(times)) == [3, 5, 7]
      assert Enum.all?(Map.keys(times), &(&1 =~ "three_test.exs"))
    end
  end

  describe "owner and evidence" do
    @describetag subject: "testing/FR-1084/S1"

    test "an archived owner is refused, a new tag is recorded once and warned on", %{
      tmp_dir: dir
    } do
      # A checkout whose suite is the app `app/`, as a package is.
      Gatehouse.GitFixture.repo!(dir, %{
        "openspec/changes/archive/2026-10-01-old-change/proposal.md" => "",
        "app/mix.exs" => "",
        "app/test.ceiling" => "quarantine 2\n",
        "app/test/a_test.exs" =>
          quarantined("ATest", ~S|@tag quarantine: {"old-change", ~D[2026-10-19]}|, "first"),
        "app/test/b_test.exs" =>
          quarantined("BTest", ~S|@tag quarantine: {"max", ~D[2026-10-19]}|, "second")
      })

      app = Path.join(dir, "app")

      for _run <- 1..2 do
        assert {:over, findings} = Quarantine.check(app, today: @today, root: dir)

        assert [refused] = findings
        assert refused.file == "test/a_test.exs"
        assert refused.detail =~ "first"
        assert refused.detail =~ "old-change"

        assert_received {:mix_shell, :info, ["quarantine: warning: test/b_test.exs:" <> warned]}
        assert warned =~ "second"
      end

      assert [%{"data" => data}] =
               Gatehouse.Events.read(dir, with_test: true, kind: "quarantined")

      assert %{"owner" => "max", "expiry" => "2026-11-02"} = data
      assert data["test"] =~ ~r/\Aapp\/test\/b_test\.exs:[0-9a-f]{12}\z/
    end

    @tag subject: "testing/FR-1084/S2"
    test "releasable after 10 passing runs since the last failure, not 9", %{tmp_dir: dir} do
      tag = ~S|@tag quarantine: {"max", ~D[2026-10-19]}|

      Gatehouse.GitFixture.repo!(dir, %{
        "app/mix.exs" => """
        defmodule Steady.MixProject do
          use Mix.Project
          def project, do: [app: :steady, version: "0.1.0", deps: []]
        end
        """,
        "app/test/test_helper.exs" => "ExUnit.start(exclude: [:quarantine])\n",
        "app/test/ten_test.exs" => quarantined("TenTest", tag, "ten in a row"),
        "app/test/nine_test.exs" => quarantined("NineTest", tag, "nine in a row")
      })

      app = Path.join(dir, "app")
      ten = Gatehouse.Tests.Flake.key(app, "test/ten_test.exs", "test ten in a row")
      nine = Gatehouse.Tests.Flake.key(app, "test/nine_test.exs", "test nine in a row")

      # With this run's pass: ten has 10 passes after its failure; nine
      # failed at run 8 and has 9 after it, 16 since the tag.
      runs =
        Enum.map(["failed" | List.duplicate("passed", 9)], &{ten, &1}) ++
          Enum.map(
            List.duplicate("passed", 7) ++ ["failed" | List.duplicate("passed", 8)],
            &{nine, &1}
          )

      for {test, outcome} <- runs do
        data = %{"test" => test, "outcome" => outcome}
        :ok = Gatehouse.Events.append(dir, "quarantine_run", data, source: "quarantine")
      end

      printed =
        capture_io(fn -> assert :ok = Quarantine.report([app], root: dir, today: @today) end)

      lines = String.split(printed, "\n")
      assert [ten_line] = Enum.filter(lines, &(&1 =~ "ten in a row"))
      assert [nine_line] = Enum.filter(lines, &(&1 =~ "nine in a row"))

      assert ten_line =~ "max"
      assert ten_line =~ "expires 2026-11-02, 13 days left"
      assert ten_line =~ "10 passes in a row"
      assert ten_line =~ "releasable"
      assert nine_line =~ "9 passes in a row"
      refute nine_line =~ "releasable"

      assert length(Gatehouse.Events.read(dir, with_test: true, kind: "quarantine_run")) ==
               length(runs) + 2
    end
  end
end

defmodule Gatehouse.Tests.QuarantineBaseTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Quarantine

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp commit(dir, message),
    do: git(dir, ~w(-c user.email=t@t -c user.name=t commit -q -am) ++ [message])

  test "the added test lines are taken against the base the project names", %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), "[base: \"trunk\", tests: [app_depth: 1]]\n")
    File.mkdir_p!(Path.join(dir, "p/test"))
    File.write!(Path.join(dir, "p/test.ceiling"), "")
    test_file = Path.join(dir, "p/test/a_test.exs")
    File.write!(test_file, "one\n")
    git(dir, ~w(init -q -b main))
    git(dir, ~w(add -A))
    commit(dir, "base")
    git(dir, ~w(update-ref refs/remotes/origin/main HEAD))
    File.write!(test_file, "one\ntwo\n")
    commit(dir, "trunk")
    git(dir, ~w(branch trunk))
    File.write!(test_file, "one\ntwo\nthree\n")

    assert Quarantine.changed_lines(dir, nil) == %{"p" => %{"test/a_test.exs" => MapSet.new([3])}}
  end
end
