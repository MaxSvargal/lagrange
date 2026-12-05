defmodule Mix.Tasks.Lagrange.UpgradeDeadlineTest do
  @moduledoc "A fetching step of the upgrade ends at a deadline and says what hung (`platform/FR-270`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  setup %{tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(Map.new(@cleared, &{&1, nil}))

    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "api.snapshot" => ""
    })

    old = record(framework, "Add the fixture package")
    write(package, %{"CHANGELOG.md" => "- a change\n"})
    new = record(framework, "Change the fixture")
    product = Path.join(tmp, "product")

    write(product, %{
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project,
          do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["compile"]]]

        defp deps do
          [
            {:lagrange, git: #{inspect(framework)}, ref: "#{old}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """
    })

    {_out, 0} =
      System.cmd("mix", ["deps.get"],
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

    %{product: product, old: old, new: new, real_mix: System.find_executable("mix")}
  end

  # A `mix` that runs `deps.update` as `body`, `deps.get` as `get` when one is given, and
  # everything else as the real one.
  defp stub_mix!(tmp, real_mix, body, get \\ nil) do
    bin = Path.join(tmp, "stub_bin")
    File.mkdir_p!(bin)
    path = Path.join(bin, "mix")

    get = if get, do: "  deps.get)\n#{get}\n    ;;\n", else: ""

    File.write!(path, """
    #!/bin/sh
    case "$1" in
      deps.update)
    #{body}
        ;;
    #{get}  *) exec #{real_mix} "$@" ;;
    esac
    """)

    File.chmod!(path, 0o755)
    LagrangeTestKit.Env.with_env(%{"PATH" => bin <> ":" <> System.get_env("PATH")})
    :ok
  end

  defp write(dir, files) do
    for {path, contents} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), contents)
    end
  end

  defp record(repo, subject) do
    git =
      &System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | &1],
        cd: repo,
        stderr_to_stdout: true
      )

    if !File.dir?(Path.join(repo, ".git")),
      do: {_out, 0} = git.(["init", "-b", "main", "--quiet"])

    {_out, 0} = git.(["add", "-A"])
    {_out, 0} = git.(["commit", "--quiet", "-m", subject])
    {sha, 0} = git.(["rev-parse", "HEAD"])
    String.trim(sha)
  end

  defp output do
    receive do
      {:mix_shell, _kind, [text]} -> text <> output()
    after
      0 -> ""
    end
  end

  # A killed process stays a zombie until its parent reaps it, and `kill -0` still finds it.
  defp alive?(pid) do
    {stat, _} = System.cmd("ps", ["-o", "stat=", "-p", String.trim(pid)], stderr_to_stdout: true)
    stat = String.trim(stat)
    stat != "" and not String.starts_with?(stat, "Z")
  end

  @tag scenario: "platform/FR-270/S1"
  test "a stalled deps.update ends at the deadline, names itself and leaves nothing running", %{
    product: product,
    old: old,
    new: new,
    real_mix: real_mix,
    tmp_dir: tmp
  } do
    # guards: the restore's deps.get runs under the same 1 s deadline as the stalled step,
    # and a real one starts a VM and reads Hex, past 1 s on any host, so the restore always
    # timed out; the restore's fetch answers at once and records that it ran.
    stub_mix!(
      tmp,
      real_mix,
      """
          echo $$ > "#{tmp}/shell.pid"
          sleep 120 &
          echo $! > "#{tmp}/child.pid"
          wait
      """,
      ~s|    echo restored > "#{tmp}/restore.ran"|
    )

    assert catch_exit(
             Mix.Tasks.Lagrange.Upgrade.run([new, "--step-timeout", "1"],
               root: product,
               shell: Mix.Shell.Process
             )
           ) == {:shutdown, 1}

    printed = output()
    assert printed =~ "deps.update"
    assert printed =~ "timed out after 1 s"
    assert printed =~ "git or network"
    assert printed =~ "restore: ok"
    assert File.exists?(Path.join(tmp, "restore.ran"))

    for file <- ["shell.pid", "child.pid"] do
      refute alive?(File.read!(Path.join(tmp, file)))
    end

    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{old}"|
  end

  @tag scenario: "platform/FR-270/S2"
  test "a zero timeout lets a slow step run to its own exit", %{
    product: product,
    old: old,
    new: new,
    real_mix: real_mix,
    tmp_dir: tmp
  } do
    stub_mix!(tmp, real_mix, """
        sleep 2
        exec #{real_mix} "$@"
    """)

    assert catch_exit(
             Mix.Tasks.Lagrange.Upgrade.run([new, "--step-timeout", "1"],
               root: product,
               shell: Mix.Shell.Process
             )
           ) == {:shutdown, 1}

    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{old}"|
    _ = output()

    Mix.Tasks.Lagrange.Upgrade.run([new, "--step-timeout", "0"],
      root: product,
      shell: Mix.Shell.Process
    )

    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{new}"|
  end

  @tag scenario: "platform/FR-270/S3"
  test "a fetching step runs with git told never to prompt and to give up on a stalled transfer",
       %{
         product: product,
         new: new,
         real_mix: real_mix,
         tmp_dir: tmp
       } do
    stub_mix!(tmp, real_mix, """
        echo "$GIT_TERMINAL_PROMPT $GIT_HTTP_LOW_SPEED_LIMIT $GIT_HTTP_LOW_SPEED_TIME" > "#{tmp}/git.env"
        exec #{real_mix} "$@"
    """)

    Mix.Tasks.Lagrange.Upgrade.run([new], root: product, shell: Mix.Shell.Process)

    assert File.read!(Path.join(tmp, "git.env")) == "0 1000 60\n"
  end
end
