defmodule Mix.Tasks.Lagrange.UpgradeTest do
  @moduledoc "A pin bump runs in one command (`platform/FR-075`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  @old """
  defmodule LagrangeFixture.Old do
    def hello, do: :world
  end
  """

  @new """
  defmodule LagrangeFixture.New do
    def hello, do: :world
  end
  """

  @upgrader """
  defmodule Mix.Tasks.LagrangeFixture.Upgrade do
    use Mix.Task

    def run([from, to | _rest]) do
      if File.exists?("fail_upgrade"), do: Mix.raise("upgrade failed")

      for path <- Path.wildcard("lib/**/*.ex"),
          from != to,
          do: File.write!(path, String.replace(File.read!(path), "LagrangeFixture.Old", "LagrangeFixture.New"))
    end
  end
  """

  setup %{tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(Map.new(@cleared, &{&1, nil}))

    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "CHANGELOG.md" => "# Changelog\n\n## Unreleased\n",
      "api.snapshot" => "module LagrangeFixture.Old\n",
      "lib/lagrange_fixture/old.ex" => @old
    })

    old = record(framework, "Add the fixture package")
    File.rm!(Path.join(package, "lib/lagrange_fixture/old.ex"))

    write(package, %{
      "lib/lagrange_fixture/new.ex" => @new,
      "lib/mix/tasks/lagrange_fixture.upgrade.ex" => @upgrader,
      "CHANGELOG.md" =>
        "# Changelog\n\n## Unreleased\n\n### Breaking\n\n- `LagrangeFixture.Old` is `LagrangeFixture.New`.\n"
    })

    new = record(framework, "Rename LagrangeFixture.Old to LagrangeFixture.New")
    product = Path.join(tmp, "product")

    write(product, %{
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project,
          do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["compile --warnings-as-errors"]]]

        defp deps do
          [
            {:lagrange, git: #{inspect(framework)}, ref: "#{old}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """,
      "lib/product.ex" =>
        "defmodule Product do\n  def hello, do: LagrangeFixture.Old.hello()\nend\n"
    })

    {_out, 0} =
      System.cmd("mix", ["deps.get"],
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

    %{product: product, old: old, new: new}
  end

  defp upgrade(product, args),
    do: Mix.Tasks.Lagrange.Upgrade.run(args, root: product, shell: Mix.Shell.Process)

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

  defp tree(product) do
    for glob <- ~w(mix.exs mix.lock lib/**/* tmp/**/*),
        path <- Path.wildcard(Path.join(product, glob)),
        File.regular?(path),
        into: %{},
        do: {path, File.read!(path)}
  end

  @tag scenario: "platform/FR-075/S1"
  test "a pin bump rewrites a renamed module, prints the gate and lists the rename", %{
    product: product,
    old: old,
    new: new
  } do
    upgrade(product, [new])

    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{new}"|
    assert File.read!(Path.join(product, "lib/product.ex")) =~ "LagrangeFixture.New.hello()"
    printed = output()
    assert printed =~ "lagrange_fixture.upgrade: ok"
    assert printed =~ "precommit: ok"

    message = File.read!(Path.join(product, "tmp/lagrange_upgrade_message.txt"))
    assert message =~ "Move the Lagrange pin to #{new}"
    assert message =~ "#{old}..#{new}"
    assert message =~ "Rename LagrangeFixture.Old to LagrangeFixture.New"
    assert message =~ "- `LagrangeFixture.Old` is `LagrangeFixture.New`."
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/message-wraps-at-68"
  test "the message wraps a long CHANGELOG line at 68 columns, keeping each span whole", %{
    product: product,
    tmp_dir: tmp
  } do
    entry =
      "- `mix lagrange.upgrade` wraps the body of the message it writes, so a CHANGELOG line " <>
        "this long reaches the commit as is, keeping `a backticked span with spaces` and " <>
        "https://example.com/a/rather/long/path/that/should/stay/on/one/line whole (`platform/FR-075`)."

    changelog = Path.join(tmp, "framework/packages/lagrange_fixture/CHANGELOG.md")
    File.write!(changelog, File.read!(changelog) <> entry <> "\n")

    long =
      record(
        Path.join(tmp, "framework"),
        "Wrap " <> String.trim(String.duplicate("each long body line ", 4))
      )

    upgrade(product, [long])

    [subject, "" | body] =
      product
      |> Path.join("tmp/lagrange_upgrade_message.txt")
      |> File.read!()
      |> String.split("\n")

    assert subject == "Move the Lagrange pin to #{long}"

    for line <- body do
      assert String.length(line) <= 68 or length(String.split(line)) == 1, line
      assert rem(length(String.split(line, "`")), 2) == 1, line
    end

    [first | rest] = Enum.drop_while(body, &(not String.starts_with?(&1, "- `mix lagrange")))
    continued = Enum.take_while(rest, &String.starts_with?(&1, "  "))

    assert continued != []
    assert Enum.join([first | Enum.map(continued, &String.trim_leading/1)], " ") == entry
    assert Enum.any?(continued, &(&1 =~ "`a backticked span with spaces`"))
    assert Enum.any?(body, &(&1 =~ ~r/^\w+ Wrap each long/))
  end

  @tag scenario: "platform/FR-075/S2"
  test "a dry run prints the diff and the message, and writes nothing", %{
    product: product,
    old: old,
    new: new
  } do
    before = tree(product)
    upgrade(product, [new, "--dry-run"])

    assert tree(product) == before
    printed = output()
    assert printed =~ ~s|- ref: "#{old}"\n+ ref: "#{new}"|
    assert printed =~ "lagrange_fixture.upgrade: planned"
    assert printed =~ "- `LagrangeFixture.Old` is `LagrangeFixture.New`."
  end

  @tag scenario: "deployment/FR-095/S7"
  test "a product with the generated playbook rewrites it before the gate", %{
    product: product,
    new: new
  } do
    write(product, %{
      "ops/ansible/site.yml" => "# Generated by `mix lagrange.host.playbook`\n- hosts: all\n"
    })

    upgrade(product, [new, "--dry-run", "--json"])

    steps = for step <- JSON.decode!(output())["steps"], do: step["step"]
    assert steps == ["pin", "lagrange_fixture.upgrade", "lagrange.host.playbook", "message"]
  end

  defp with_skills(product, status) do
    mix = Path.join(product, "mix.exs")

    File.write!(
      mix,
      mix
      |> File.read!()
      |> String.replace(
        ~s|app: :product, version: "0.1.0",|,
        ~s|app: :product, version: "0.1.0", usage_rules: [file: "AGENTS.md"], elixirc_paths: if(Mix.env() == :dev, do: ["lib", "dev"], else: ["lib"]),|
      )
    )

    write(product, %{
      "dev/usage_rules_sync.ex" => """
      defmodule Mix.Tasks.UsageRules.Sync do
        use Mix.Task

        def run(["--yes"]) do
          File.mkdir_p!("tmp")
          File.write!("tmp/synced_at", File.read!("mix.exs"))
          File.write!("tmp/synced_in", to_string(Mix.env()))
          if #{status} != 0, do: System.halt(#{status})
        end
      end
      """
    })
  end

  @tag scenario: "platform/FR-075/S3"
  test "a bump resyncs the skills in dev at the new pin, before the gate", %{
    product: product,
    new: new
  } do
    with_skills(product, 0)
    LagrangeTestKit.Env.with_env(%{"MIX_ENV" => "test"})

    upgrade(product, [new, "--json"])

    steps = for step <- JSON.decode!(output())["steps"], do: {step["step"], step["result"]}

    assert Enum.drop(steps, 3) == [
             {"lagrange_fixture.upgrade", "ok"},
             {"usage_rules.sync", "ok"},
             {"precommit", "ok"},
             {"message", "ok"}
           ]

    assert File.read!(Path.join(product, "tmp/synced_at")) =~ ~s|ref: "#{new}"|
    assert File.read!(Path.join(product, "tmp/synced_in")) == "dev"
  end

  @tag scenario: "platform/FR-075/S4"
  test "a dry run plans the resync only for a product with the config, and runs nothing", %{
    product: product,
    new: new
  } do
    steps = fn ->
      upgrade(product, [new, "--dry-run", "--json"])

      for step <- JSON.decode!(output())["steps"], do: step["step"]
    end

    refute "usage_rules.sync" in steps.()

    with_skills(product, 0)

    assert steps.() == ["pin", "lagrange_fixture.upgrade", "usage_rules.sync", "message"]
    refute File.exists?(Path.join(product, "tmp/synced_at"))
  end

  test "a failed resync fails the task and still runs the gate", %{product: product, new: new} do
    with_skills(product, 3)

    catch_exit(upgrade(product, [new]))

    printed = output()
    assert printed =~ "usage_rules.sync: failed (exit 3)"
    assert printed =~ "precommit: ok"
  end

  defp with_copies(product) do
    write(product, %{
      ".gatehouse/skills.json" =>
        ~s|{"files": {".claude/skills/a/SKILL.md": "1", ".agents/skills/a/SKILL.md": "1"}}|,
      "lib/skills.ex" => """
      defmodule Mix.Tasks.Gatehouse.Openspec.Skills do
        use Mix.Task

        def run(args) do
          File.mkdir_p!("tmp")
          File.write!("tmp/refreshed", [Enum.join(args, " "), File.read!("mix.exs")], [:append])
        end
      end
      """
    })
  end

  @tag scenario: "platform/FR-381/S1"
  test "a bump refreshes the recorded skill copies at the new pin, before the gate", %{
    product: product,
    new: new
  } do
    with_copies(product)
    upgrade(product, [new, "--json"])

    steps = for step <- JSON.decode!(output())["steps"], do: {step["step"], step["result"]}

    assert Enum.take(steps, -3) == [
             {"gatehouse.openspec.skills", "ok"},
             {"precommit", "ok"},
             {"message", "ok"}
           ]

    refreshed = File.read!(Path.join(product, "tmp/refreshed"))
    assert [_, _] = String.split(refreshed, "--agents agents,claude")
    assert refreshed =~ ~s|ref: "#{new}"|
  end

  @tag scenario: "platform/FR-381/S2"
  test "only a product with recorded skill copies has their step", %{product: product, new: new} do
    steps = fn ->
      upgrade(product, [new, "--dry-run", "--json"])
      for step <- JSON.decode!(output())["steps"], do: step["step"]
    end

    refute "gatehouse.openspec.skills" in steps.()
    with_copies(product)
    assert steps.() == ["pin", "lagrange_fixture.upgrade", "gatehouse.openspec.skills", "message"]
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/json-prints-the-steps"
  test "--json prints the steps and their results", %{product: product, new: new} do
    upgrade(product, [new, "--dry-run", "--json"])

    assert %{
             "steps" => [
               %{"step" => "pin"},
               %{"step" => "lagrange_fixture.upgrade", "result" => "planned"},
               %{"step" => "message"}
             ]
           } =
             JSON.decode!(output())
  end

  # platform/FR-272: the ref the checkout holds is checked against the pin's own
  # URL, never through the redirect to the checkout that `deps.update` fetches by.
  @tag subject: "Mix.Tasks.Lagrange.Upgrade/checks-the-url-not-the-checkout"
  test "a ref only the framework checkout has is refused naming the pin's URL", %{
    product: product,
    new: new,
    tmp_dir: tmp
  } do
    unreachable = "https://lagrange.invalid/lagrange.git"

    for file <- ["mix.exs", "mix.lock"] do
      path = Path.join(product, file)

      File.write!(
        path,
        String.replace(File.read!(path), Path.join(tmp, "framework"), unreachable)
      )
    end

    before = tree(product)

    assert_raise Mix.Error, ~r/Could not read #{Regex.escape(unreachable)}/, fn ->
      upgrade(product, [new])
    end

    assert tree(product) == before
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/refuses-an-unknown-ref"
  test "a ref the framework checkout lacks leaves the pin as it is", %{product: product} do
    before = tree(product)

    assert_raise Mix.Error, ~r/no ref deadbeef/, fn ->
      upgrade(product, ["deadbeef"])
    end

    assert tree(product) == before
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/refuses-a-ref-on-no-branch"
  test "a commit on no branch of LAGRANGE_PATH leaves the pin as it is and says to branch it", %{
    product: product,
    tmp_dir: tmp
  } do
    framework = Path.join(tmp, "framework")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PATH" => framework})
    {_out, 0} = System.cmd("git", ["-C", framework, "switch", "--quiet", "--detach"])
    write(framework, %{"packages/lagrange_fixture/CHANGELOG.md" => "# Changelog\n"})
    detached = record(framework, "Commit on no branch")
    before = tree(product)

    assert_raise Mix.Error, ~r/on no branch.*git -C #{framework} branch/s, fn ->
      upgrade(product, [detached])
    end

    assert tree(product) == before
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/retries-after-a-failed-upgrader"
  test "a failed upgrader puts the pin back, so the next run applies the steps", %{
    product: product,
    old: old,
    new: new
  } do
    File.write!(Path.join(product, "fail_upgrade"), "")

    assert catch_exit(upgrade(product, [new])) == {:shutdown, 1}

    printed = output()
    assert printed =~ "lagrange_fixture.upgrade: failed"
    assert printed =~ "restore: ok"
    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{old}"|
    assert File.read!(Path.join(product, "mix.lock")) =~ old

    {head, 0} =
      System.cmd("git", ["-C", Path.join(product, "deps/lagrange"), "rev-parse", "HEAD"])

    assert String.trim(head) == old

    File.rm!(Path.join(product, "fail_upgrade"))
    upgrade(product, [new])

    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{new}"|
    assert File.read!(Path.join(product, "lib/product.ex")) =~ "LagrangeFixture.New.hello()"
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/from-overrides-the-pinned-ref"
  test "--from runs the upgraders for a product whose pin moved without them", %{
    product: product,
    old: old,
    new: new
  } do
    mix_exs = Path.join(product, "mix.exs")
    File.write!(mix_exs, String.replace(File.read!(mix_exs), old, new))

    {_out, 0} =
      System.cmd("mix", ["deps.update", "lagrange"],
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

    upgrade(product, [new, "--from", old])

    assert File.read!(Path.join(product, "lib/product.ex")) =~ "LagrangeFixture.New.hello()"
    assert File.read!(Path.join(product, "tmp/lagrange_upgrade_message.txt")) =~ "#{old}..#{new}"
  end

  @tag scenario: "platform/FR-105/S4"
  test "a dep the product restates from the new ref's packages stops the bump before the pin", %{
    product: product,
    tmp_dir: tmp
  } do
    framework = Path.join(tmp, "framework")
    sandbox = ~s|{:ex_sandbox, github: "FoundryStack/ex_sandbox", ref: "85ac91c", override: true}|

    write(framework, %{
      "packages/lagrange_fixture/mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0", deps: [#{sandbox}]]\nend\n|
    })

    pinning = record(framework, "Pin ex_sandbox")
    mix_exs = Path.join(product, "mix.exs")

    restated =
      ~s|{:ex_sandbox, github: "FoundryStack/ex_sandbox", ref: "d7776fe", override: true}|

    File.write!(
      mix_exs,
      String.replace(File.read!(mix_exs), "\n    ]\n", ",\n      #{restated}\n    ]\n")
    )

    before = tree(product)

    assert catch_exit(upgrade(product, [pinning])) == {:shutdown, 1}

    assert tree(product) == before
    printed = output()

    assert printed =~
             "mix.exs:11: ex_sandbox is declared by lagrange_fixture: delete this line, " <>
               "and add :ex_sandbox to extra_applications if the product calls it"

    refute printed =~ "pin: "
  end

  @tag subject: "platform/FR-131/S1"
  test "a package named only in a comment adds none of its dependencies to the pre-check", %{
    product: product,
    tmp_dir: tmp
  } do
    framework = Path.join(tmp, "framework")

    dashboard =
      ~s|{:phoenix_live_dashboard, github: "phoenixframework/phoenix_live_dashboard", ref: "1"}|

    write(framework, %{
      "packages/lagrange_admin_kit/api.snapshot" => "",
      "packages/lagrange_admin_kit/mix.exs" =>
        ~s|defmodule LagrangeAdminKit.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_admin_kit, version: "0.1.0", deps: [#{dashboard}]]\nend\n|
    })

    kit = record(framework, "Add the admin kit")
    mix_exs = Path.join(product, "mix.exs")

    declared =
      "# Only `lagrange_admin_kit` declares it, and this app does not depend on that kit.\n" <>
        ~s|      {:phoenix_live_dashboard, "~> 0.9"}|

    File.write!(
      mix_exs,
      String.replace(File.read!(mix_exs), "\n    ]\n", ",\n      #{declared}\n    ]\n")
    )

    upgrade(product, [kit, "--dry-run"])
    printed = output()

    refute printed =~ "phoenix_live_dashboard"
    assert printed =~ "pin: planned"
  end

  @tag scenario: "platform/FR-105/S6"
  test "a new ref that moves a package's pin refreshes the product's lock before the upgraders",
       %{product: product, tmp_dir: tmp} do
    framework = Path.join(tmp, "framework")
    sandbox = Path.join(tmp, "sandbox")

    write(sandbox, %{
      "mix.exs" =>
        ~s|defmodule SandboxFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :sandbox_fixture, version: "0.1.0"]\nend\n|,
      "lib/sandbox_fixture.ex" => "defmodule SandboxFixture do\nend\n"
    })

    first = record(sandbox, "First sandbox")

    write(sandbox, %{
      "lib/sandbox_fixture.ex" => "defmodule SandboxFixture do\n  def v, do: 2\nend\n"
    })

    second = record(sandbox, "Second sandbox")

    pin = fn ref ->
      write(framework, %{
        "packages/lagrange_fixture/mix.exs" =>
          ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0", deps: [{:sandbox_fixture, git: #{inspect(sandbox)}, ref: "#{ref}"}]]\nend\n|
      })

      record(framework, "Pin sandbox_fixture at #{ref}")
    end

    pinned = pin.(first)
    moved = pin.(second)
    mix_exs = Path.join(product, "mix.exs")
    File.write!(mix_exs, Regex.replace(~r/ref: "\w+"/, File.read!(mix_exs), ~s|ref: "#{pinned}"|))

    for args <- [["deps.update", "lagrange"], ["deps.get"]] do
      {_out, 0} =
        System.cmd("mix", args,
          cd: product,
          env: Enum.map(@cleared, &{&1, nil}),
          stderr_to_stdout: true
        )
    end

    assert File.read!(Path.join(product, "mix.lock")) =~ first

    upgrade(product, [moved, "--json"])

    steps = for step <- JSON.decode!(output())["steps"], do: {step["step"], step["result"]}

    assert Enum.take(steps, 4) == [
             {"pin", "ok"},
             {"deps.update", "ok"},
             {"deps.get", "ok"},
             {"lagrange_fixture.upgrade", "ok"}
           ]

    assert File.read!(Path.join(product, "mix.lock")) =~ second
  end

  @nimble_options ~s|{:hex, :nimble_options, "1.1.1", "e3a492d54d85fc3fd7c5baf411d9d2852922f66e69476317787a7b2bb000a61b", [:mix], [], "hexpm", "821b2470ca9442c4b6984882fe9bb0389371b8ddec4d45a9504f00a66f650b44"}|

  @tag scenario: "platform/FR-105/S7"
  test "a package dep moved from hex to git keeps its children at the framework lock's versions",
       %{product: product, tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(%{"HEX_OFFLINE" => "1"})
    framework = Path.join(tmp, "framework")
    sandbox = Path.join(tmp, "sandbox")

    write(sandbox, %{
      "mix.exs" =>
        ~s|defmodule SandboxFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :sandbox_fixture, version: "0.1.0", deps: [{:nimble_options, "~> 1.0"}]]\nend\n|,
      "lib/sandbox_fixture.ex" => "defmodule SandboxFixture do\nend\n"
    })

    tagged = record(sandbox, "Sandbox on git")

    write(framework, %{
      "packages/lagrange_fixture/mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0", deps: [{:sandbox_fixture, git: #{inspect(sandbox)}, ref: "#{tagged}"}]]\nend\n|,
      "mix.lock" => """
      %{
        "nimble_options": #{@nimble_options},
        "sandbox_fixture": {:git, #{inspect(sandbox)}, "#{tagged}", [ref: "#{tagged}"]},
      }
      """
    })

    moved = record(framework, "Take sandbox_fixture from git")
    lock = Path.join(product, "mix.lock")

    hexed =
      ~s|{:hex, :sandbox_fixture, "0.1.0", "00", [:mix], [{:nimble_options, "~> 1.0", [hex: :nimble_options, repo: "hexpm", optional: false]}], "hexpm", "00"}|

    File.write!(
      lock,
      String.replace(
        File.read!(lock),
        "\n}",
        ~s|\n  "nimble_options": #{@nimble_options},\n  "sandbox_fixture": #{hexed},\n}|
      )
    )

    upgrade(product, [moved, "--json"])

    steps = for step <- JSON.decode!(output())["steps"], do: {step["step"], step["result"]}
    assert {"deps.get", "ok"} in steps
    locked = Mix.Dep.Lock.read(lock)
    assert elem(locked[:nimble_options], 2) == "1.1.1"
    assert elem(locked[:sandbox_fixture], 0) == :git
  end

  @nimble_options_new ~s|{:hex, :nimble_options, "1.2.0", "73e5c5fecb08e59f390e0f59c2320b585d72470dbdd9230a469e06881b9dd4a8", [:mix], [], "hexpm", "3a784a75ef9e407619c8c9e98239b1acd29216deb737044a8c1063e2671ce6d9"}|

  @prewarm_writer """
  defmodule Mix.Tasks.LagrangeGen.Prewarm.Lock do
    use Mix.Task

    def run(argv), do: File.write!("docker/sandbox-prewarm/writer.args", Enum.join(argv, " "))
  end

  """

  defp carrying(product, tmp, product_version, ref_version) do
    LagrangeTestKit.Env.with_env(%{"HEX_OFFLINE" => "1"})
    framework = Path.join(tmp, "framework")
    entry = &if(&1 == "1.2.0", do: @nimble_options_new, else: @nimble_options)
    write(framework, %{"mix.lock" => ~s|%{\n  "nimble_options": #{entry.(ref_version)},\n}\n|})
    ref = record(framework, "Lock nimble_options #{ref_version}")
    mix_exs = Path.join(product, "mix.exs")
    declared = ~s|{:nimble_options, "~> 1.0"}|

    File.write!(
      mix_exs,
      @prewarm_writer <>
        String.replace(File.read!(mix_exs), "\n    ]\n", ",\n      #{declared}\n    ]\n")
    )

    lock = ~s|  "nimble_options": #{entry.(product_version)},\n|
    product_lock = Path.join(product, "mix.lock")

    File.write!(
      product_lock,
      String.replace(File.read!(product_lock), "\n}", "\n" <> lock <> "}")
    )

    write(product, %{
      "docker/sandbox-prewarm/mix.exs" =>
        ~s|defmodule Prewarm.MixProject do\n  use Mix.Project\n  def project, do: [app: :prewarm, version: "0.1.0", deps: [#{declared}]]\nend\n|,
      "docker/sandbox-prewarm/mix.lock" => "%{\n" <> lock <> "}\n"
    })

    upgrade(product, [ref, "--json"])
    steps = for step <- JSON.decode!(output())["steps"], do: {step["step"], step["result"]}

    version = fn path -> elem(Mix.Dep.Lock.read(Path.join(product, path))[:nimble_options], 2) end
    {steps, version.("mix.lock"), version.("docker/sandbox-prewarm/mix.lock")}
  end

  @tag subject: ["platform/FR-108/S1", "platform/FR-108/S3"]
  test "a shared dependency moves up to the new ref's version in both locks, then the prebuilt writer runs",
       %{product: product, tmp_dir: tmp} do
    {steps, locked, prebuilt} = carrying(product, tmp, "1.1.1", "1.2.0")

    assert {"deps.get", "ok"} in steps
    assert {"lagrange_gen.prewarm.lock", "ok"} in steps
    assert locked == "1.2.0"
    assert prebuilt == "1.2.0"
    assert File.read!(Path.join(product, "docker/sandbox-prewarm/writer.args")) == "--write"
  end

  @tag subject: "platform/FR-108/S2"
  test "a product ahead of the new ref keeps its version", %{product: product, tmp_dir: tmp} do
    {steps, locked, prebuilt} = carrying(product, tmp, "1.2.0", "1.1.1")

    assert {"deps.get", "ok"} in steps
    assert locked == "1.2.0"
    assert prebuilt == "1.2.0"
  end

  @tag scenario: "platform/FR-105/S8"
  test "an undeclared dependency the product holds above the new ref's keeps its version",
       %{product: product, tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(%{"HEX_OFFLINE" => "1"})
    framework = Path.join(tmp, "framework")
    write(framework, %{"mix.lock" => ~s|%{\n  "nimble_options": #{@nimble_options},\n}\n|})
    ref = record(framework, "Lock nimble_options 1.1.1")
    lock = Path.join(product, "mix.lock")

    File.write!(
      lock,
      String.replace(
        File.read!(lock),
        "\n}",
        ~s|\n  "nimble_options": #{@nimble_options_new},\n}|
      )
    )

    upgrade(product, [ref, "--json"])

    steps = for step <- JSON.decode!(output())["steps"], do: {step["step"], step["result"]}
    assert {"deps.get", "ok"} in steps
    assert elem(Mix.Dep.Lock.read(lock)[:nimble_options], 2) == "1.2.0"
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/reports-a-restated-hex-range"
  test "a restated hex range is reported and the bump goes on", %{product: product, tmp_dir: tmp} do
    framework = Path.join(tmp, "framework")

    write(framework, %{
      "packages/lagrange_fixture/mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0", deps: [{:jason, "~> 1.2"}]]\nend\n|
    })

    ranged = record(framework, "Take jason")
    mix_exs = Path.join(product, "mix.exs")

    File.write!(
      mix_exs,
      String.replace(File.read!(mix_exs), "\n    ]\n", ~s|,\n      {:jason, "~> 1.4"}\n    ]\n|)
    )

    upgrade(product, [ranged, "--dry-run"])
    printed = output()

    assert printed =~ "mix.exs:11: jason is declared by lagrange_fixture: delete this line"
    assert printed =~ "restated deps: reported"
    assert printed =~ "pin: planned"
  end

  @handing_task """
  defmodule Mix.Tasks.Lagrange.Upgrade do
    use Mix.Task

    def run(args) do
      strict = [from: :string, handed_off: :boolean, json: :boolean]
      {opts, [ref], []} = OptionParser.parse(args, strict: strict)
      File.write!("handed_off", inspect({ref, opts}))
      result = if File.exists?("fail_upgrade"), do: "failed", else: "ok"

      steps = [
        %{step: "lagrange_fixture.upgrade", result: result},
        %{step: "new ref step", result: "ok"},
        %{step: "message", result: "ok"}
      ]

      if opts[:json],
        do: IO.puts(JSON.encode!(%{steps: steps})),
        else: Enum.each(steps, &IO.puts("\#{&1.step}: \#{&1.result}"))

      if result == "failed", do: exit({:shutdown, 1})
    end
  end
  """

  defp handing(tmp, task \\ @handing_task) do
    framework = Path.join(tmp, "framework")

    write(framework, %{
      "packages/lagrange_fixture/lib/mix/tasks/lagrange.upgrade.ex" => task
    })

    record(framework, "Hand the bump off to the new ref's task")
  end

  defp steps(printed) do
    [line] = printed |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, ~s({"steps")))
    for step <- JSON.decode!(line)["steps"], do: step["step"]
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/handed-off-leaves-the-restore"
  test "a handed-off run with a failing upgrader neither pins nor restores", %{
    product: product,
    old: old,
    new: new
  } do
    mix_exs = Path.join(product, "mix.exs")
    File.write!(mix_exs, String.replace(File.read!(mix_exs), old, new))

    {_out, 0} =
      System.cmd("mix", ["deps.update", "lagrange"],
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

    File.write!(Path.join(product, "fail_upgrade"), "")
    run = ["--from", old, "--handed-off", "--json"]

    assert catch_exit(upgrade(product, [new | run])) == {:shutdown, 1}

    assert steps(output()) == ["deps.update", "deps.get", "lagrange_fixture.upgrade"]
    assert File.read!(mix_exs) =~ ~s|ref: "#{new}"|
  end

  @tag scenario: ["platform/FR-130/S1", "platform/FR-130/S3"]
  test "a bump hands off to the new ref's task, and one JSON document holds both runs", %{
    product: product,
    old: old,
    tmp_dir: tmp
  } do
    hand = handing(tmp)
    upgrade(product, [hand, "--json"])

    assert steps(output()) == [
             "pin",
             "deps.update",
             "deps.get",
             "lagrange_fixture.upgrade",
             "new ref step",
             "message"
           ]

    assert File.read!(Path.join(product, "handed_off")) ==
             inspect({hand, [from: old, handed_off: true, json: true]})
  end

  @tag subject: "Mix.Tasks.Lagrange.Upgrade/handed-off-step-timeout"
  test "the step deadline reaches a new ref's task that declares it, and only that one", %{
    product: product,
    old: old,
    tmp_dir: tmp
  } do
    task =
      String.replace(
        @handing_task,
        "json: :boolean]",
        "json: :boolean, step_timeout: :integer]"
      )

    hand = handing(tmp, task)

    upgrade(product, [hand, "--step-timeout", "42"])

    assert File.read!(Path.join(product, "handed_off")) ==
             inspect({hand, [from: old, handed_off: true, step_timeout: 42]})
  end

  @tag scenario: "platform/FR-130/S2"
  test "a failure in the new ref's run puts the pin, the lock and the checkout back", %{
    product: product,
    old: old,
    tmp_dir: tmp
  } do
    hand = handing(tmp)
    File.write!(Path.join(product, "fail_upgrade"), "")

    assert catch_exit(upgrade(product, [hand])) == {:shutdown, 1}

    printed = output()
    assert File.exists?(Path.join(product, "handed_off"))
    assert printed =~ "lagrange_fixture.upgrade: failed"
    assert printed =~ "restore: ok"
    assert File.read!(Path.join(product, "mix.exs")) =~ ~s|ref: "#{old}"|
    assert File.read!(Path.join(product, "mix.lock")) =~ old
    refute File.read!(Path.join(product, "mix.lock")) =~ hand

    {head, 0} =
      System.cmd("git", ["-C", Path.join(product, "deps/lagrange"), "rev-parse", "HEAD"])

    assert String.trim(head) == old
  end
end
