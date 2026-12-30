# protects: coding-loop/FR-12474 a landing unit per repository; deployment/FR-2204 the steward, health and waste units run the build the converge made of the checkout's HEAD, compile nothing and wait on no build lock; deployment/FR-2205 each of their commands starts through lagrange-as with the steward's account
# guards: loop_host tasks/steward_checkout.yml templates/lagrange-steward.service.j2 templates/lagrange-landing@.service.j2 templates/lagrange-health.service.j2 templates/lagrange-waste.service.j2
defmodule LagrangeHost.StewardPrebuiltTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @units ~w(lagrange-steward lagrange-landing@ lagrange-health lagrange-waste)
  @unset for name <-
               ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_OS_CONCURRENCY_LOCK),
             do: {name, nil}

  @bins %{
    "lagrange-as" => ~S{#!/bin/sh
[ "$1" = lagrange-steward ] || exit 64
shift
exec "$@"
},
    "mix" => ~S'#!/bin/sh
echo "mix $*" >> "${0%/*}/../log"
mkdir -p "${MIX_BUILD_PATH:-_build/dev}/lib"
'
  }

  setup %{tmp_dir: dir} do
    write_bins(dir, @bins)
    git(~w(init --initial-branch=main #{checkout(dir)}))
    commit(dir, %{"mix.lock" => "%{}\n", ".gitignore" => "/_build/\n"})
    :ok
  end

  defp checkout(dir), do: Path.join(dir, "checkout")

  defp commit(dir, files) do
    for {name, text} <- files do
      path = Path.join(checkout(dir), name)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, text)
    end

    git(~w(add .), cd: checkout(dir))
    git(~w(commit -m change), cd: checkout(dir))
    git(~w(rev-parse HEAD), cd: checkout(dir))
  end

  # The role's templates, each rendered with its defaults, in one Ansible start.
  defp render(dir, texts, vars) do
    [src, dest] = for name <- ["all.j2", "all.txt"], do: Path.join(dir, name)
    File.write!(src, Enum.join(texts, "\n=====\n"))

    vars =
      Map.merge(
        %{
          "lagrange_loop_as" => Path.join(dir, "bin/lagrange-as"),
          "lagrange_loop_mix_real" => Path.join(dir, "bin/mix"),
          "lagrange_steward_checkout" => checkout(dir),
          "lagrange_loop_owner" => %{"name" => "dev1"}
        },
        vars
      )

    {out, status} =
      System.cmd(
        @render,
        [src, dest, "@" <> Path.join(@loop_host, "defaults/main.yml"), JSON.encode!(vars)],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    dest |> File.read!() |> String.split("\n=====\n")
  end

  defp units(dir, vars \\ %{}) do
    texts =
      for unit <- @units, do: File.read!(Path.join(@loop_host, "templates/#{unit}.service.j2"))

    Enum.zip(@units, render(dir, texts, vars))
  end

  defp task(part) do
    Path.join(@loop_host, "tasks/steward_checkout.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(&1["name"] =~ part)) || flunk("no task of steward_checkout.yml says #{part}")
  end

  # The compile step of the converge, run in the checkout as `lagrange-checkout-setup` runs it.
  defp build(dir, vars \\ %{}) do
    step = task("Dependencies are fetched")["ansible.builtin.command"]["argv"] |> List.last()
    [step] = render(dir, [step], vars)
    # A second apart, as the newest builds are told by their time.
    for old <- builds(dir), do: File.touch!(old, File.stat!(old, time: :posix).mtime - 2)

    System.cmd("sh", ["-c", step], cd: checkout(dir), env: @unset, stderr_to_stdout: true)
  end

  defp builds(dir), do: Path.wildcard(Path.join(checkout(dir), "_build/steward-*"))

  # What the converge writes for the units, from the checkout as it stands.
  defp build_env(dir) do
    argv = task("What the steward's setup last ran against")["ansible.builtin.command"]["argv"]

    {state, 0} =
      System.cmd("sh", ["-c", Enum.at(argv, 5), "sh", checkout(dir), Path.join(dir, "no-stamp")])

    [text] =
      render(dir, [task("The units run the build")["ansible.builtin.copy"]["content"]], %{
        "lagrange_steward_state" => %{"stdout_lines" => String.split(state, "\n", trim: true)}
      })

    for line <- String.split(text, "\n", trim: true),
        not String.starts_with?(line, "#"),
        do: line |> String.split("=", parts: 2) |> List.to_tuple()
  end

  defp commands(unit),
    do:
      Regex.scan(~r/^Exec(?:Start|Condition)=(.*)$/m, unit, capture: :all_but_first)
      |> List.flatten()

  # Runs one line of a unit as systemd does: `$$` is a dollar sign, the environment is the unit's file.
  defp start(dir, line, env) do
    System.cmd("timeout", ["60", "sh", "-c", String.replace(line, "$$", "$")],
      cd: checkout(dir),
      env: Enum.uniq_by(env ++ @unset, &elem(&1, 0)),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "coding-loop/FR-12474/S7"
  test "each repository the policy names has a landing timer of its own", %{tmp_dir: dir} do
    policy =
      ~s([allow: [[id: "a", repo: "shop"], [id: "b", repo: "lagrange"], [id: "c", repo: "shop"]]])

    assert render(dir, ["{{ lagrange_landing_timers | to_json }}"], %{
             "lagrange_steward_policy" => policy
           }) == [~s(["lagrange-landing@shop.timer", "lagrange-landing@lagrange.timer"])]
  end

  @tag scenario: "deployment/FR-2204/S1"
  test "each unit sets the build of the checkout HEAD and compiles and checks nothing",
       %{tmp_dir: dir} do
    first = git(~w(rev-parse HEAD), cd: checkout(dir))
    assert {_, 0} = build(dir)
    assert {_, path} = List.keyfind(build_env(dir), "MIX_BUILD_PATH", 0)
    assert path == Path.join(checkout(dir), "_build/steward-#{first}")
    assert File.dir?(path)

    head = commit(dir, %{"lib/a.ex" => "# the lock stays\n"})
    assert {_, 0} = build(dir)
    assert {_, path} = List.keyfind(build_env(dir), "MIX_BUILD_PATH", 0)
    assert path == Path.join(checkout(dir), "_build/steward-#{head}")
    assert File.dir?(path)

    for {name, unit} <- units(dir) do
      assert unit =~ "EnvironmentFile=/etc/lagrange/steward-build.env\n", name
      assert [_ | _] = starts = Enum.filter(commands(unit), &(&1 =~ "lagrange.loop")), name

      for line <- starts do
        assert line =~ "#{dir}/bin/mix do deps.loadpaths --no-deps-check --no-compile + ", name
      end
    end
  end

  @tag scenario: "deployment/FR-2204/S1"
  test "a unit whose build directory is missing does not start and names it", %{tmp_dir: dir} do
    gone = Path.join(checkout(dir), "_build/steward-gone")

    for {name, unit} <- units(dir) do
      assert [_, condition] = Regex.run(~r/^ExecCondition=(.*)$/m, unit), name
      # 1 to 254 would skip the unit in silence.
      assert {out, 255} = start(dir, condition, [{"MIX_BUILD_PATH", gone}])
      assert out =~ gone, name
      assert length(String.split(out, "\n", trim: true)) == 1, out
    end

    refute File.read!(Path.join(dir, "log")) =~ "mix"
  end

  @tag scenario: "deployment/FR-2204/S1"
  test "a first build that failed ends the converge before the units change, and says why",
       %{tmp_dir: dir} do
    write_bins(dir, %{"mix" => "#!/bin/sh\necho 'the lock names no such app' >&2\nexit 1\n"})
    step = task("Dependencies are fetched")["ansible.builtin.command"]["argv"] |> List.last()
    [step] = render(dir, [step], %{})
    setup = Path.join(@loop_host, "files/lagrange-checkout-setup")

    assert {out, 1} =
             System.cmd("sh", [setup, checkout(dir), "60", step],
               env: @unset,
               stderr_to_stdout: true
             )

    assert ["the lock names no such app", named] = String.split(out, "\n", trim: true)
    assert named =~ ~r/^the step 'build=.*' exited 1$/

    env = task("The units run the build")
    assert "lagrange_steward_setup is skipped or lagrange_steward_setup.rc == 0" in env["when"]

    argv = task("The build the units name exists")["ansible.builtin.command"]["argv"]
    file = Path.join(dir, "steward-build.env")

    check = fn ->
      System.cmd("sh", ["-c", Enum.at(argv, 2), "sh", file], stderr_to_stdout: true)
    end

    assert {_, 1} = check.()
    gone = Path.join(checkout(dir), "_build/steward-gone")
    File.write!(file, "# written\nMIX_BUILD_PATH=#{gone}\n")
    assert {out, 1} = check.()
    assert out =~ gone
    File.mkdir_p!(gone)
    assert {"", 0} = check.()
  end

  @tag scenario: "deployment/FR-2204/S1"
  test "the newest two builds stay, and an older one while a pass runs on it", %{tmp_dir: dir} do
    [one, two, three, four] =
      for n <- 1..4 do
        head = commit(dir, %{"n" => "#{n}"})
        assert {_, 0} = build(dir)
        path = Path.join(checkout(dir), "_build/steward-#{head}")

        if n == 2 do
          held =
            Port.open({:spawn_executable, System.find_executable("flock")}, [
              :binary,
              args: ["-s", path, "sh", "-c", "echo held; read _"]
            ])

          assert_receive {^held, {:data, "held\n"}}, 30_000
        end

        path
      end

    assert Enum.sort(builds(dir)) == Enum.sort([two, three, four])
    refute File.exists?(one)
  end

  @tag scenario: "deployment/FR-2204/S2"
  test "passes started as their units start them never wait on a held build lock", %{tmp_dir: dir} do
    real = Path.expand("../../bin/mix", :code.lib_dir(:elixir))
    vars = %{"lagrange_loop_mix_real" => real}

    head =
      commit(dir, %{
        "mix.exs" => """
        defmodule Fixture.MixProject do
          use Mix.Project
          def project, do: [app: :fixture, version: "0.1.0", deps: [{:fixture_loop, path: "loop"}]]
        end
        """,
        "loop/mix.exs" => """
        defmodule FixtureLoop.MixProject do
          use Mix.Project
          def project, do: [app: :fixture_loop, version: "0.1.0"]
        end
        """,
        "loop/lib/task.ex" => """
        defmodule Mix.Tasks.Lagrange.Loop do
          use Mix.Task
          def run(args) do
            Mix.Task.run("compile", ["--no-compile", "--no-validate-compile-env"])
            IO.puts("pass " <> hd(args) <> " on " <> Mix.Project.build_path())
          end
        end
        """
      })

    assert {out, 0} = build(dir, vars)
    path = Path.join(checkout(dir), "_build/steward-#{head}")
    assert File.dir?(path), out

    for lock <- [path, Path.join(checkout(dir), "_build/dev")] do
      code = ~s|Mix.Project.with_build_lock(fn -> IO.puts("held"); IO.gets("") end)|

      holder =
        Port.open({:spawn_executable, real}, [
          :binary,
          :stderr_to_stdout,
          args: ["run", "--no-compile", "--no-deps-check", "--no-start", "-e", code],
          cd: checkout(dir),
          env:
            for({name, nil} <- @unset, name != "MIX_BUILD_PATH", do: {~c"#{name}", false}) ++
              [{~c"MIX_BUILD_PATH", ~c"#{lock}"}]
        ])

      assert_receive {^holder, {:data, "held" <> _}}, 60_000
    end

    env = build_env(dir)

    for {name, unit} <- units(dir, vars), line <- commands(unit) do
      {out, status} = start(dir, line, env)
      assert status == 0, "#{name} exited #{status}: #{out}"
      refute out =~ "Waiting for lock", name
      if line =~ "lagrange.loop", do: assert(out =~ ~r/^pass \w+ on #{path}$/m, out)
    end
  end

  @tag scenario: "deployment/FR-2205/S1"
  test "every start and condition goes through the helper as the steward", %{tmp_dir: dir} do
    for {name, unit} <- units(dir) do
      assert length(commands(unit)) >= 2, name

      for line <- commands(unit),
          do: assert(String.starts_with?(line, "#{dir}/bin/lagrange-as lagrange-steward "), line)

      refute unit =~ "MISE_", name
    end
  end
end
