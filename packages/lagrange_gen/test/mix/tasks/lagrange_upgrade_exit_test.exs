defmodule Mix.Tasks.Lagrange.UpgradeExitTest do
  @moduledoc "An upgrade that left work behind does not pass (`platform/FR-090`)."
  # Sync: node_cwd -- the task reads the product from the working directory and the Mix env, which the test changes
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)
  @place "lib/locator.ex:2 names lagrange.exs, which the upgrade removes"

  @upgrader """
  defmodule Mix.Tasks.LagrangeFixture.Upgrade do
    use Mix.Task

    def run(_argv) do
      if File.exists?("lib/locator.ex") do
        IO.puts(:stderr, "lagrange.exs stays until these stop naming it:\\n#{@place}")
        exit({:shutdown, 1})
      end

      File.rm!("lagrange.exs")
    end
  end
  """

  setup %{tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(Map.new(@cleared, &{&1, nil}))
    previous_shell = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous_shell) end)

    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "api.snapshot" => ""
    })

    old = record(framework, "Add the fixture package")
    write(package, %{"lib/mix/tasks/lagrange_fixture.upgrade.ex" => @upgrader})
    new = record(framework, "Add the fixture's upgrader")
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
      """,
      "lagrange.exs" => "%{}\n",
      "lib/locator.ex" => """
      defmodule Locator do
        def framework(root), do: root |> Path.join("lagrange.exs") |> File.read!()
      end
      """
    })

    {_out, 0} =
      System.cmd("mix", ["deps.get"],
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

    %{product: product, old: old, new: new}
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

    if !File.dir?(Path.join(repo, ".git")), do: {_out, 0} = git.(["init", "--quiet"])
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

  @tag scenario: "platform/FR-090/S1"
  test "an upgrader that keeps lagrange.exs fails the task, which names the source", %{
    product: product,
    old: old,
    new: new
  } do
    assert catch_exit(File.cd!(product, fn -> Mix.Tasks.Lagrange.Upgrade.run([new]) end)) ==
             {:shutdown, 1}

    printed = output()
    assert printed =~ @place
    assert printed =~ "lagrange_fixture.upgrade: failed"
    assert File.exists?(Path.join(product, "lagrange.exs"))
    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{old}"|

    File.rm!(Path.join(product, "lib/locator.ex"))
    File.cd!(product, fn -> Mix.Tasks.Lagrange.Upgrade.run([new]) end)

    refute File.exists?(Path.join(product, "lagrange.exs"))
    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{new}"|
  end

  @tag scenario: "platform/FR-090/S1"
  test "--json keeps the place in the failed step", %{product: product, new: new} do
    assert catch_exit(
             File.cd!(product, fn -> Mix.Tasks.Lagrange.Upgrade.run([new, "--json"]) end)
           ) ==
             {:shutdown, 1}

    %{"steps" => steps} = JSON.decode!(output())
    failed = Enum.find(steps, &(&1["step"] == "lagrange_fixture.upgrade"))

    assert failed["result"] == "failed"
    assert failed["output"] =~ @place
  end
end
