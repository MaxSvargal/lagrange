defmodule Ops.CanaryLandedTest do
  @moduledoc "`mix lagrange.canary --landed SHA` builds the landed commit's non-blocking products where it landed (`testing/FR-295`)."
  use ExUnit.Case, async: true

  # protects: testing/FR-295

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Reads the Lagrange checkout it is built against, then fails its precommit.
  @failing """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project,
      do: [
        app: :fixture,
        version: "0.0.0",
        aliases: [
          precommit: fn _ ->
            File.write!("seen", File.read!(Path.join(System.fetch_env!("LAGRANGE_PATH"), "marker")))
            Mix.raise("precommit: 1 failed, 0 skipped: openspec.ash.sync")
          end,
          test: ["compile"]
        ]
      ]
  end
  """

  defp git!(dir, args) do
    identity = ["-c", "user.name=t", "-c", "user.email=t@t"]
    {out, 0} = System.cmd("git", identity ++ args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp repo(dir, files) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    git!(Path.dirname(dir), ["init", "--quiet", "--initial-branch=main", dir])
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "--quiet", "-m", "fixture"])
  end

  @tag scenario: "testing/FR-295/S9"
  test "the landed commit is built where it landed", %{tmp_dir: tmp} do
    for name <- ["gate", "rest"],
        do: repo(Path.join(tmp, name), %{"mix.exs" => @failing, ".gitignore" => "/_build/\n"})

    canary =
      inspect(%{
        gate: [git: Path.join(tmp, "gate"), ref: "main", blocking: true],
        rest: [git: Path.join(tmp, "rest"), ref: "main"],
        gone: [git: Path.join(tmp, "no-such-repo"), ref: "main"]
      })

    lagrange = Path.join(tmp, "lagrange")
    files = %{"marker" => "landed", "ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"}
    repo(lagrange, files)
    landed = git!(lagrange, ["rev-parse", "HEAD"])

    File.write!(Path.join(lagrange, "marker"), "later")
    git!(lagrange, ["commit", "--quiet", "-am", "later"])

    assert {{:warned, warned}, ["rest:precommit"]} = Ops.Canary.landed(lagrange, landed)
    assert warned =~ "fail rest"
    assert warned =~ "skipped gone fetch"
    assert warned =~ String.slice(landed, 0, 7)
    assert File.read!(Path.join(lagrange, "tmp/canary/rest/seen")) == "landed"
    refute File.exists?(Path.join(lagrange, "tmp/canary/gate"))
    refute File.exists?(Path.join(lagrange, "tmp/landed/#{landed}"))
  end

  @tag scenario: "deployment/FR-419/S4"
  test "axonn is skipped by name before any fetch", %{tmp_dir: tmp} do
    repo(Path.join(tmp, "rest"), %{"mix.exs" => @failing, ".gitignore" => "/_build/\n"})
    axonn = Path.join(tmp, "axonn-source")

    canary =
      inspect(%{
        axonn: [git: axonn, ref: "main", host: true, never_built: false, skip: false],
        rest: [git: Path.join(tmp, "rest"), ref: "main"]
      })

    lagrange = Path.join(tmp, "lagrange")
    repo(lagrange, %{"marker" => "landed", "ops/canary.exs" => canary, ".gitignore" => "/tmp/\n"})
    landed = git!(lagrange, ["rev-parse", "HEAD"])

    bin = Path.join(tmp, "bin")
    record = Path.join(tmp, "record")
    File.mkdir_p!(bin)
    real = System.find_executable("git")

    File.write!(Path.join(bin, "git"), """
    #!/bin/sh
    echo "git $*" >> "#{record}"
    exec "#{real}" "$@"
    """)

    File.chmod!(Path.join(bin, "git"), 0o755)

    ops = Path.expand("..", __DIR__)
    code = "Ops.Canary.landed(#{inspect(lagrange)}, #{inspect(landed)}, host: true)"

    {out, 0} =
      System.cmd(
        "sh",
        [
          "-c",
          ~s(PATH="$1:$PATH" exec "$2" run --no-compile --no-deps-check --no-start -e "$3"),
          "sh",
          bin,
          System.find_executable("mix"),
          code
        ],
        cd: ops,
        env: [{"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    assert out =~ "axonn: skipped on the host"
    assert out =~ "rest"
    refute File.read!(record) =~ axonn
    refute File.exists?(Path.join(lagrange, "tmp/canary/axonn"))
    assert File.exists?(Path.join(lagrange, "tmp/canary/rest"))
  end
end
