defmodule Gatehouse.Tests.RepeatBaseTest do
  # protects: the seed-repeat's rerun at the base of a failure in a file the diff does not touch (testing/FR-1250, testing/FR-1251)
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Tests.{Lanes, Repeat}

  defmodule Pinned do
    def at_once, do: 4
    def cases, do: 2
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A stand-in `mix`: the seeded runs fail in the odd partitions; a run of
  # the file alone fails, or hangs, as `lib/mode` of the tree it runs in says.
  defp stand_in!(root) do
    mix = Path.join(root, "bin/mix")
    File.mkdir_p!(Path.dirname(mix))

    File.write!(mix, """
    #!/bin/sh
    echo "$PWD $@" >> "#{root}/log"
    [ "$1" = compile ] && exit 0
    case "$*" in
      *test/seed_test.exs*)
        grep -q slow lib/mode && sleep 5
        grep -q flaky lib/mode || { echo "1 test, 0 failures"; exit 0; }
        ;;
      *)
        [ $((MIX_TEST_PARTITION % 2)) = 1 ] || { echo "1 test, 0 failures"; exit 0; }
        ;;
    esac
    printf '\\n  1) test fails under odd seeds (SeedTest)\\n     test/seed_test.exs:4\\n     Assertion failed\\n\\n1 test, 1 failure\\n'
    """)

    File.chmod!(mix, 0o755)
    mix
  end

  # A repository whose base holds `mode`, and a lane that changes `lane` of
  # the files `lane_files` names.
  defp fixture!(root, mode, lane_files) do
    repo = Path.join(root, "repo")
    File.mkdir_p!(repo)

    repo!(repo, %{
      "pkg/mix.exs" => "",
      "pkg/lib/mode" => mode,
      "pkg/lib/other.ex" => "",
      "pkg/test/seed_test.exs" => ""
    })

    git!(repo, ["checkout", "-q", "-b", "lane"])
    for {rel, body} <- lane_files, do: put!(repo, rel, body)
    commit!(repo, "lane")
    {repo, String.trim(git!(repo, ["rev-parse", "main"]))}
  end

  defp run(repo, root, opts \\ []) do
    pool = Lanes.slot_pool(units: 4, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)

    Repeat.packages(
      repo,
      ["pkg"],
      4,
      [base: "main", table: Pinned, mix: stand_in!(root), slots: pool] ++ opts
    )
  end

  defp log(root), do: root |> Path.join("log") |> File.read!()

  @tag scenario: "testing/FR-1250/S1"
  test "a test that fails at the base too is attributed to the base", %{tmp_dir: root} do
    {repo, base} = fixture!(root, "flaky", %{"pkg/lib/other.ex" => "# lane\n"})

    assert [%{test: "test fails under odd seeds (SeedTest)", seed: seed, base: ^base}] =
             run(repo, root)

    assert log(root) =~ ~r/gatehouse-base\S* test --seed #{seed} .*test\/seed_test.exs/
  end

  @tag scenario: "testing/FR-1250/S2"
  test "a test that passes at the base stays the lane's", %{tmp_dir: root} do
    {repo, base} = fixture!(root, "ok", %{"pkg/lib/mode" => "flaky"})

    error = assert_raise Mix.Error, fn -> run(repo, root) end

    assert error.message =~ "test fails under odd seeds (SeedTest) fails with --seed"
    assert error.message =~ "passed 3 of 3 at the base #{base}"
  end

  @tag scenario: "testing/FR-1250/S3"
  test "a failure in a touched file is not rerun",
       %{tmp_dir: root} do
    {repo, _base} = fixture!(root, "flaky", %{"pkg/test/seed_test.exs" => "# lane\n"})

    assert_raise Mix.Error, ~r/fails with --seed/, fn -> run(repo, root) end
    refute log(root) =~ "seed_test.exs"
  end

  @tag scenario: "testing/FR-1250/S3"
  test "a base rerun past its deadline names the deadline", %{tmp_dir: root} do
    {repo, _base} = fixture!(root, "slow flaky", %{"pkg/lib/other.ex" => "# lane\n"})

    error = assert_raise Mix.Error, fn -> run(repo, root, rerun_deadline: 1000) end
    assert error.message =~ "the base could not answer"
    assert error.message =~ "1 s deadline"
  end

  @tag scenario: "testing/FR-1251/S1"
  test "a base flake is a `base_rerun` event and the step passes", %{tmp_dir: root} do
    {repo, base} = fixture!(root, "flaky", %{"pkg/lib/other.ex" => "# lane\n"})

    assert [%{seed: seed}] = run(repo, root)

    name_hash =
      :crypto.hash(:sha256, "test fails under odd seeds")
      |> Base.encode16(case: :lower)
      |> binary_part(0, 12)

    assert [%{"data" => data}] =
             repo |> Gatehouse.Events.read(with_test: true, kind: "flake") |> only("base_rerun")

    assert data == %{
             "test" => "pkg/test/seed_test.exs:" <> name_hash,
             "seed" => seed,
             "base" => base,
             "runs" => 1,
             "failed" => 1
           }
  end

  @tag scenario: "testing/FR-1251/S3"
  test "a second sighting of the same test writes a second event under one key",
       %{tmp_dir: root} do
    {repo, _base} = fixture!(root, "flaky", %{"pkg/lib/other.ex" => "# lane\n"})

    run(repo, root)
    run(repo, root)

    events = repo |> Gatehouse.Events.read(with_test: true, kind: "flake") |> only("base_rerun")
    assert length(events) == 2
    assert events |> Enum.map(& &1["data"]["test"]) |> Enum.uniq() |> length() == 1
  end

  @tag scenario: "testing/FR-1250/S1"
  test "with the rerun off the failure stays the lane's", %{tmp_dir: root} do
    {repo, _base} = fixture!(root, "flaky", %{"pkg/lib/other.ex" => "# lane\n"})

    assert_raise Mix.Error, ~r/fails with --seed/, fn -> run(repo, root, base_rerun: false) end
    refute log(root) =~ "seed_test.exs"
  end

  defp only(events, source), do: Enum.filter(events, &(&1["source"] == source))
end
