defmodule Gatehouse.ShellcheckStepTest do
  use ExUnit.Case, async: true

  # Each seam scoped to this test; it holds until the test ends.
  defp scoped(key, value, fun) do
    Gatehouse.Config.put_scoped(key, value)
    fun.()
  end

  alias Gatehouse.{Config, GitFixture, Result}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fake """
  #!/bin/sh
  printf '%s\\n' "$@" > "$(dirname "$0")/argv"
  status=0
  for arg in "$@"; do
    case "$arg" in
      *.sh) grep -n ' $@' "$arg" | while IFS=: read -r line _; do
              echo "$arg:$line:4: error: Double quote array expansions to avoid re-splitting elements. [SC2068]"
            done
            grep -q ' $@' "$arg" && status=1 ;;
    esac
  done
  exit $status
  """

  defp fake_shellcheck(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    path = Path.join(bin, "shellcheck")
    File.write!(path, @fake)
    File.chmod!(path, 0o755)
    path
  end

  defp shellcheck(config),
    do: Enum.find(Gatehouse.Gates.steps(:precommit, config), &(&1.name == "shellcheck"))

  @tag scenario: "testing/FR-1133/S1"
  test "a warning in a changed script fails the step naming its file and line, and an unchanged script is not read",
       %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)

    GitFixture.repo!(repo, %{
      ".gatehouse.exs" => "[gates: [preset: :product]]\n",
      "scripts/run.sh" => "#!/bin/sh\necho \"$1\"\n",
      "scripts/old.sh" => "#!/bin/sh\ncp $@ /tmp\n"
    })

    GitFixture.put!(repo, "scripts/run.sh", "#!/bin/sh\necho \"$1\"\ncp $@ /tmp\n")
    fake = fake_shellcheck(dir)
    config = Config.read(repo)

    [result] =
      scoped(:root, repo, fn ->
        scoped(:shellcheck, fake, fn ->
          Gatehouse.Gates.run([shellcheck(config)],
            changed: ["scripts/run.sh", "lib/notes.ex"],
            planner: Gatehouse.Planner.function(config)
          )
        end)
      end)

    assert %Result{status: :failed, message: message} = result
    assert message =~ "scripts/run.sh:3:"
    argv = File.read!(Path.join(dir, "bin/argv"))
    assert argv =~ "-S\nwarning"
    assert argv =~ "scripts/run.sh"
    refute argv =~ "scripts/old.sh"
  end

  @tag scenario: "testing/FR-1259/S2"
  test "a whole run reads a tracked extension-less file with a shell shebang", %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)

    GitFixture.repo!(repo, %{
      "scripts/run.sh" => "#!/bin/sh\necho ok\n",
      "files/lane-gate" => "#!/usr/bin/env bash\necho ok\n",
      "files/tool" => "#!/usr/bin/env python3\nprint(1)\n",
      "files/notes.txt" => "#!/bin/sh\n"
    })

    fake = fake_shellcheck(dir)

    assert :ok =
             scoped(:shellcheck, fake, fn ->
               Gatehouse.Shellcheck.run(repo, [])
               :ok
             end)

    argv = File.read!(Path.join(dir, "bin/argv"))
    assert argv =~ "scripts/run.sh"
    assert argv =~ "files/lane-gate"
    refute argv =~ "files/tool"
    refute argv =~ "notes.txt"
  end

  test "with no shellcheck and no Docker the step fails naming how to install it", %{
    tmp_dir: dir
  } do
    File.write!(Path.join(dir, "a.sh"), "#!/bin/sh\n")

    result =
      scoped(:shellcheck, Path.join(dir, "no-shellcheck"), fn ->
        scoped(:docker, Path.join(dir, "no-docker"), fn ->
          Gatehouse.Shellcheck.run(dir, ["a.sh"])
        end)
      end)

    assert {:error, message} = result
    assert message =~ "install"
  end
end
