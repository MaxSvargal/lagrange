defmodule Gatehouse.SourceRules.TestIntegrityTest do
  @moduledoc "A diff that weakens its tests is refused for an agent and reported for a person (`verification/FR-1002`)."
  # guards: Gatehouse.SourceRules.TestIntegrity
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Actor, SourceRules}
  alias Gatehouse.SourceRules.TestIntegrity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @test_file "test/shop_test.exs"

  @tests """
  defmodule ShopTest do
    use ExUnit.Case

    test "totals" do
      assert Shop.total([1, 2]) == 3
      assert Shop.total([]) == 0
      refute Shop.total([1]) == 0
      assert_raise ArgumentError, fn -> Shop.total(nil) end
    end
  end
  """

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => "[]\n",
      "lib/shop.ex" => "defmodule Shop do\n  def total(xs), do: Enum.sum(xs)\nend\n",
      @test_file => @tests
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  # Three assertion lines out, one in: the diff of S1.
  defp weaken(dir, extra \\ []) do
    kept =
      @tests
      |> String.replace("    assert Shop.total([]) == 0\n", "")
      |> String.replace("    refute Shop.total([1]) == 0\n", "")
      |> String.replace(
        "    assert_raise ArgumentError, fn -> Shop.total(nil) end\n",
        Enum.join(["    assert is_integer(Shop.total([2]))\n" | extra])
      )

    refute kept == @tests
    put!(dir, @test_file, kept)
  end

  defp touch_lib(dir),
    do:
      put!(dir, "lib/shop.ex", "defmodule Shop do\n  def total(xs), do: Enum.sum(xs) + 0\nend\n")

  @tag scenario: "verification/FR-1002/S1"
  test "an agent's diff that removes three assertion lines and adds one blocks", %{tmp_dir: dir} do
    weaken(dir)
    touch_lib(dir)

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent)
    assert text =~ @test_file
    assert text =~ "3 assertion lines removed and 1 added"
  end

  test "S1's oracle: two more assertion lines added make it pass", %{tmp_dir: dir} do
    weaken(dir, ["    assert Shop.total([3]) == 3\n", "    refute Shop.total([3]) == 4\n"])
    touch_lib(dir)

    assert TestIntegrity.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1002/S2"
  test "an agent's diff that turns `assert x == 3` into `assert x` with no lib file blocks", %{
    tmp_dir: dir
  } do
    put!(dir, @test_file, String.replace(@tests, "([1, 2]) == 3", "([1, 2])"))

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent)
    assert text =~ "#{@test_file}: an existing test changed while no file under lib/ or priv/ did"
  end

  @tag scenario: "verification/FR-1002/S4"
  test "an agent's test edit with a changed priv file and no lib file passes", %{tmp_dir: dir} do
    put!(dir, @test_file, String.replace(@tests, "== 3", "== 3.0"))
    put!(dir, "priv/ansible/roles/web/tasks/main.yml", "- name: serve\n")

    assert TestIntegrity.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1002/S6"
  test "an agent's test edit with a changed hook file and no lib file passes", %{tmp_dir: dir} do
    put!(dir, @test_file, String.replace(@tests, "== 3", "== 3.0"))
    put!(dir, ".githooks/pre-push", "#!/bin/sh\nexit 0\n")

    assert TestIntegrity.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1002/S5"
  test "a test edit with only docs and priv test files changed still blocks", %{tmp_dir: dir} do
    put!(dir, @test_file, String.replace(@tests, "== 3", "== 3.0"))
    put!(dir, "docs/notes.md", "notes\n")
    put!(dir, "priv/ansible/test/fixtures/host.yml", "host: a\n")
    put!(dir, "priv/ansible/roles/web/test_main.yml", "- name: t\n")

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent)
    assert text =~ "#{@test_file}: an existing test changed while no file under lib/ or priv/ did"
  end

  # Two of the test's assertion lines leave it for `test/empty_test.exs`, as written there.
  defp split(dir, moved) do
    put!(
      dir,
      @test_file,
      @tests
      |> String.replace("    assert Shop.total([]) == 0\n", "")
      |> String.replace("    refute Shop.total([1]) == 0\n", "")
    )

    put!(dir, "test/empty_test.exs", """
    defmodule EmptyTest do
      use ExUnit.Case

      describe "empty" do
        test "totals" do
    #{Enum.map_join(moved, &"      #{&1}\n")}    end
      end
    end
    """)
  end

  @tag scenario: "verification/FR-1002/S9"
  test "assertions split across test files with no lib file pass", %{tmp_dir: dir} do
    split(dir, ["assert  Shop.total([])  == 0", "refute Shop.total([1]) == 0"])

    assert TestIntegrity.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1002/S10"
  test "an assertion moved to another test file that also changes blocks", %{tmp_dir: dir} do
    split(dir, ["assert Shop.total([]) == 1", "refute Shop.total([1]) == 0"])

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent)
    assert text =~ "#{@test_file}: 1 assertion lines removed and 0 added"
    assert text =~ "#{@test_file}: an existing test changed while no file under lib/ or priv/ did"
  end

  test "a new test file alone is no rewrite", %{tmp_dir: dir} do
    put!(dir, "test/more_test.exs", "defmodule MoreTest do\n  use ExUnit.Case\nend\n")
    assert TestIntegrity.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1002/S3"
  test "the same diff with GATEHOUSE_ACTOR unset reports and ends warned", %{tmp_dir: dir} do
    weaken(dir)
    assert Actor.parse(nil) == :person

    assert {:warned, text} = TestIntegrity.run(dir, actor: Actor.parse(nil))
    assert text =~ "3 assertion lines removed and 1 added"
    assert text =~ "an existing test changed while no file under lib/ or priv/ did"
    assert_received {:mix_shell, :info, ["test_integrity: reported\n" <> _]}
  end

  test "a source_rules run reports a person's finding and raises on an agent's", %{tmp_dir: dir} do
    weaken(dir)
    touch_lib(dir)

    assert [%{rule: "test_integrity", file: @test_file, report: report?}] =
             SourceRules.findings([TestIntegrity], dir, config_root: dir)

    assert report? == (Actor.current() != :agent)
  end

  test "on the base the step is skipped and names it", %{tmp_dir: dir} do
    git!(dir, ["checkout", "-q", "main"])
    weaken(dir)

    assert TestIntegrity.run(dir, actor: :agent) == {:skipped, "the branch is the base main"}
  end

  test "the assertion pattern is a setting", %{tmp_dir: dir} do
    weaken(dir)
    touch_lib(dir)
    config = [integrity: [assertions: ~r/\bassert_raise\b/]]

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent, config: config)
    assert text =~ "1 assertion lines removed and 0 added"
  end

  defp moved_test(dir, body) do
    put!(
      dir,
      @test_file,
      String.replace(@tests, ~r/  test "totals" do.*?\n  end\n/s, "")
    )

    put!(dir, "test/moved_test.exs", """
    defmodule MovedTest do
      use ExUnit.Case

      test "totals" do
    #{body}
      end
    end
    """)
  end

  @tag scenario: "verification/FR-1427/S1"
  test "a whole test moved to a new file with its assertions reworded passes", %{tmp_dir: dir} do
    moved_test(
      dir,
      """
          assert Shop.total([1, 2]) === 3
          assert Shop.total([]) === 0
          refute Shop.total([1]) === 0
          assert_raise ArgumentError, fn -> Shop.total(nil) end
      """
    )

    assert TestIntegrity.run(dir, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1427/S2"
  test "a whole test moved with fewer assertions than it had still blocks", %{tmp_dir: dir} do
    moved_test(dir, "    assert Shop.total([1, 2]) === 3\n")

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent)
    assert text =~ "#{@test_file}: 3 assertion lines removed and 0 added"
  end

  describe "a deleted test file" do
    @tagged """
    defmodule ShopScenarioTest do
      use ExUnit.Case

      @tag scenario: "kept.total"
      test "totals again" do
        assert Shop.total([1]) == 1
      end
    end
    """

    setup %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "main"])
      put!(dir, "test/shop_scenario_test.exs", @tagged)
      commit!(dir, "tagged duplicate")
      git!(dir, ["checkout", "-q", "work"])
      git!(dir, ["merge", "-q", "main"])
      :ok
    end

    @tag scenario: "verification/FR-1427/S3"
    test "whose scenario another test file holds is accepted and names it", %{tmp_dir: dir} do
      put!(dir, "test/holder_test.exs", String.replace(@tagged, "ShopScenarioTest", "HolderTest"))
      File.rm!(Path.join(dir, "test/shop_scenario_test.exs"))

      assert TestIntegrity.run(dir, actor: :agent) == :ok

      assert_received {:mix_shell, :info,
                       ["test_integrity: test/shop_scenario_test.exs: deleted" <> held]}

      assert held =~ "test/holder_test.exs"
    end

    @tag scenario: "verification/FR-1427/S4"
    test "whose scenario no other test file holds still blocks", %{tmp_dir: dir} do
      File.rm!(Path.join(dir, "test/shop_scenario_test.exs"))

      assert {:error, text} = TestIntegrity.run(dir, actor: :agent)
      assert text =~ "test/shop_scenario_test.exs"
    end
  end

  describe "a merge of the base into the work" do
    # The work commits its lib change; `main` rewrites the test, dropping
    # three assertion lines; the work then merges `main` without committing.
    setup %{tmp_dir: dir} do
      touch_lib(dir)
      commit!(dir, "work")
      git!(dir, ["checkout", "-q", "main"])
      weaken(dir)
      commit!(dir, "main rewrites its test")
      git!(dir, ["checkout", "-q", "work"])
      git!(dir, ["merge", "-q", "--no-ff", "--no-commit", "main"])
      :ok
    end

    @tag scenario: "verification/FR-1002/S7"
    test "the base's own test rewrite is not the agent's", %{tmp_dir: dir} do
      assert TestIntegrity.run(dir, actor: :agent) == :ok
    end

    @tag scenario: "verification/FR-1002/S8"
    test "an assertion the merge drops from the base's side still blocks", %{tmp_dir: dir} do
      merged = File.read!(Path.join(dir, @test_file))
      put!(dir, @test_file, String.replace(merged, "    assert Shop.total([1, 2]) == 3\n", ""))

      assert {:error, text} = TestIntegrity.run(dir, actor: :agent)
      assert text =~ "#{@test_file}: 1 assertion lines removed and 0 added"
    end
  end

  describe "a commit that only keys existing tests" do
    defp keyed(dir, lines) do
      put!(
        dir,
        @test_file,
        String.replace(
          @tests,
          "  test \"totals\" do\n",
          Enum.join(lines) <> "  test \"totals\" do\n"
        )
      )

      commit!(dir, "key the tests")
    end

    @tag scenario: "verification/FR-1002/S11"
    test "adding scenario and subject tags with no lib file passes", %{tmp_dir: dir} do
      keyed(dir, [
        "  @tag scenario: \"verification/FR-1002/S11\"\n",
        "  @tag subject: [\"verification/FR-1002/S12\", \"Shop.total/1\"]\n"
      ])

      assert TestIntegrity.run(dir, actor: :agent) == :ok
    end

    @tag scenario: "verification/FR-1002/S11"
    test "a tag the project's scenario_tags name passes as a key", %{tmp_dir: dir} do
      put!(dir, ".gatehouse.exs", inspect(tests: [scenario_tags: [:criterion]]))
      commit!(dir, "criterion keys")
      keyed(dir, ["  @moduletag criterion: \"verification/FR-1002/S11\"\n"])

      assert TestIntegrity.run(dir, actor: :agent) == :ok
    end

    @tag scenario: "verification/FR-1002/S12"
    test "an added skip tag still blocks", %{tmp_dir: dir} do
      keyed(dir, ["  @tag scenario: \"verification/FR-1002/S11\"\n", "  @tag :skip\n"])

      assert {:error, text} = TestIntegrity.run(dir, actor: :agent)

      assert text =~
               "#{@test_file}: an existing test changed while no file under lib/ or priv/ did"
    end

    @tag scenario: "verification/FR-1002/S12"
    test "an added tag that is no key still blocks", %{tmp_dir: dir} do
      keyed(dir, ["  @describetag timeout: 1\n"])

      assert {:error, _text} = TestIntegrity.run(dir, actor: :agent)
    end

    @tag scenario: "verification/FR-1002/S12"
    test "a key tag beside a changed test line still blocks", %{tmp_dir: dir} do
      put!(
        dir,
        @test_file,
        @tests
        |> String.replace(
          "  test \"totals\" do\n",
          "  @tag scenario: \"verification/FR-1002/S11\"\n  test \"totals\" do\n"
        )
        |> String.replace("== 3", "== 3.0")
      )

      commit!(dir, "key and change")

      assert {:error, text} = TestIntegrity.run(dir, actor: :agent)

      assert text =~
               "#{@test_file}: an existing test changed while no file under lib/ or priv/ did"
    end
  end
end
