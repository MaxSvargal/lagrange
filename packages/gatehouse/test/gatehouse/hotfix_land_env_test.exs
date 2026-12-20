# protects: landing/FR-008 - a hotfix landing from a shell with no MIX_ENV compiles a product whose gate code names a test-only module.
# Plain ExUnit: the case is a fixture Mix project landed by the task in its own `elixir` process, as a shell starts it.
defmodule Gatehouse.HotfixLandEnvTest do
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "landing/FR-008/S1"
  test "a product whose gate module names a test-only module lands from a shell with no MIX_ENV",
       %{tmp_dir: dir} do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)

    GitFixture.repo!(seed, %{
      "mix.exs" => """
      defmodule HotfixEnvFixture.MixProject do
        use Mix.Project

        def project,
          do: [app: :hotfix_env_fixture, version: "0.1.0", elixirc_paths: paths(Mix.env()), deps: []]

        defp paths(:test), do: ["lib", "test/support"]
        defp paths(_env), do: ["lib"]
      end
      """,
      "lib/fixture_gates.ex" => """
      defmodule HotfixEnvFixture.Gates do
        def steps(_gate), do: HotfixEnvFixture.TestOnly.steps()
      end
      """,
      "test/support/test_only.ex" => """
      defmodule HotfixEnvFixture.TestOnly do
        def steps, do: []
      end
      """,
      ".gatehouse.exs" => "[]\n",
      ".gitignore" => "_build/\n"
    })

    remote = Path.join(dir, "remote.git")
    GitFixture.git!(dir, ["clone", "-q", "--bare", seed, remote])
    work = Path.join(dir, "work")
    GitFixture.git!(dir, ["clone", "-q", remote, work])
    GitFixture.git!(work, ["config", "user.name", "t"])
    GitFixture.git!(work, ["config", "user.email", "t@t"])
    GitFixture.git!(work, ["checkout", "-q", "-b", "hotfix/x"])
    GitFixture.put!(work, "a.txt", "a\n")
    GitFixture.commit!(work, "fix")

    land =
      "Application.ensure_all_started(:mix); Mix.Tasks.Gatehouse.Hotfix.Land.run(System.argv())"

    {out, status} =
      System.cmd(
        "sh",
        ["-c", "#{System.find_executable("elixir")} -e '#{land}'"],
        cd: work,
        env: [
          {"MIX_ENV", nil},
          {"ELIXIR_ERL_OPTIONS", Enum.map_join(:code.get_path(), " ", &"-pa #{&1}")}
        ],
        stderr_to_stdout: true
      )

    assert status == 0, out
    assert out =~ "compile: ok"
    refute out =~ "tests:"
    head = work |> GitFixture.git!(["rev-parse", "HEAD"]) |> String.trim()
    assert GitFixture.git!(remote, ["rev-parse", "main"]) |> String.trim() == head
  end
end
