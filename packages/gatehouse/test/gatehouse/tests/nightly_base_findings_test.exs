defmodule Gatehouse.Tests.NightlyBaseFindingsTest do
  @moduledoc "`testing/FR-1496`: a red the newest nightly proof of main shares is a base finding."
  # protects: a suite step passes a failed test file the base's newest nightly failed too and the diff leaves alone, and fails one whose closure the diff changes
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @test_file "red/test/red_test.exs"

  defp git!(root, args) do
    {out, 0} =
      System.cmd("git", args,
        cd: root,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  defp put!(root, rel, body) do
    File.mkdir_p!(Path.dirname(Path.join(root, rel)))
    File.write!(Path.join(root, rel), body)
  end

  # A repository whose main holds an app with one failing test, a mirror
  # whose newest nightly record failed it, and a branch changing `touched`.
  setup %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    git!(root, ~w(init -q -b main))

    put!(root, "red/mix.exs", """
    defmodule Red.MixProject do
      use Mix.Project

      def project, do: [app: :red, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    put!(root, "red/test/test_helper.exs", "ExUnit.start()\n")

    put!(root, @test_file, """
    defmodule Red.RedTest do
      use ExUnit.Case, async: true

      test "is red on main", do: flunk("red on main")
    end
    """)

    put!(root, "notes/readme.txt", "notes\n")
    git!(root, ~w(add -A))
    git!(root, ~w(commit -q -m main))
    tip = git!(root, ~w(rev-parse main))

    mirror = Path.join(dir, "mirror.git")
    File.mkdir_p!(mirror)
    git!(root, ["remote", "add", "origin", mirror])
    log = Path.join(dir, "prepush-#{String.slice(tip, 0, 8)}.log")
    File.write!(log, "the suite failed in: red\nfailed test files: #{@test_file}\n")
    File.write!(Path.join(mirror, "lagrange-green-full"), "#{tip}\tfailed #{log}\n")

    git!(root, ~w(checkout -q -b lane))
    %{root: root, tip: tip, log: log}
  end

  defp branch!(root, rel) do
    File.write!(Path.join(root, rel), "# lane\n", [:append])
    git!(root, ~w(commit -q -am lane))
  end

  defp lanes, do: [{"red", "red", [], [{"MIX_ENV", "test"}]}]

  defp run(root),
    do:
      Lanes.run(lanes(), nil,
        root: root,
        base: "main",
        compile: false,
        metered: false,
        alone_reruns: 1
      )

  describe "testing/FR-1496/S1" do
    @describetag scenario: "testing/FR-1496/S1"

    test "a red the nightly of main shares, outside the diff's closures, is a base finding",
         %{root: root, tip: tip, log: log} do
      branch!(root, "notes/readme.txt")

      assert {:warned, detail} = run(root)
      assert detail =~ "base findings: #{@test_file}"
      assert detail =~ "nightly #{tip}"
      assert detail =~ log
    end
  end

  describe "testing/FR-1496/S2" do
    @describetag scenario: "testing/FR-1496/S2"

    test "a red in a file whose closure the diff changes is the branch's", %{root: root} do
      branch!(root, @test_file)

      error = assert_raise Mix.Error, fn -> run(root) end
      assert error.message =~ "the suite failed in: red"
      assert error.message =~ "failed test files: #{@test_file}"
    end

    test "a record older than the base's tip by more than a day names no base finding",
         %{root: root} do
      record = root |> Path.dirname() |> Path.join("mirror.git/lagrange-green-full")
      File.touch!(record, System.os_time(:second) - 2 * 86_400)
      branch!(root, "notes/readme.txt")

      assert_raise Mix.Error, ~r/the suite failed in: red/, fn -> run(root) end
    end
  end
end
