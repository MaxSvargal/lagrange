# protects: platform/FR-317 a raise lane moves one pin and hands on only a
# green lane.
defmodule Lagrange.Loop.PinRaiseTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, PinRaise}

  @key "pin-raise:dep"

  # A bare fixture dependency with commits A, G and M on `main`, `green` at
  # G unless `green: false`, and a side commit X that descends from none.
  defp dependency!(dir, opts \\ []) do
    work = Path.join(dir, "dep-work")
    File.mkdir_p!(work)
    git!(work, ["init", "-q", "-b", "main"])
    git!(work, ["config", "user.email", "d@example.com"])
    git!(work, ["config", "user.name", "D"])
    git!(work, ["config", "commit.gpgsign", "false"])

    [a, g, m] =
      for name <- ~w(a g m) do
        write!(work, name, name)
        git!(work, ["add", "-A"])
        git!(work, ["commit", "-q", "-m", name])
        commit(work, "HEAD")
      end

    git!(work, ["checkout", "-q", "--orphan", "side"])
    write!(work, "x", "x")
    git!(work, ["add", "-A"])
    git!(work, ["commit", "-q", "-m", "x"])
    x = commit(work, "HEAD")
    git!(work, ["checkout", "-q", "main"])

    if Keyword.get(opts, :green, true), do: git!(work, ["branch", "green", g])

    bare = Path.join(dir, "dep.git")
    git!(dir, ["clone", "-q", "--bare", work, bare])
    %{url: bare, a: a, g: g, m: m, x: x}
  end

  defp mix_exs(entry),
    do: """
    defmodule Consumer.MixProject do
      use Mix.Project

      def project,
        do: [app: :consumer, version: "0.1.0", deps: deps(), aliases: [precommit: &precommit/1]]

      defp deps, do: [#{entry}]

      defp precommit(_) do
        [code | output] = String.split(System.get_env("PIN_RAISE_STUB", "0"), ":", parts: 2)
        IO.puts(Enum.join(output))
        if code != "0", do: exit({:shutdown, String.to_integer(code)})
      end
    end
    """

  defp entry(dep),
    do: ~s({:dep, git: "#{dep.url}", ref: "#{dep.a}", manager: :make, app: false, compile: false})

  defp lock(dep),
    do: """
    %{
      "dep": {:git, "#{dep.url}", "#{dep.a}", [ref: "#{dep.a}"]},
    }
    """

  # A consumer pinning `dep` at A, with a bare mirror as its `origin` and
  # the intake prefix `intake` (`nil` for none).
  defp consumer!(dir, dep, opts \\ []) do
    land =
      if i = Keyword.get(opts, :intake, "train/"),
        do: "[land: [intake: #{inspect(i)}]]",
        else: "[]"

    root =
      repo!(dir, %{},
        config: land,
        files: %{
          "mix.exs" => mix_exs(Keyword.get(opts, :entry, entry(dep))),
          "mix.lock" => lock(dep),
          ".gitignore" => "/deps\n/_build\n/tmp\n"
        }
      )

    mirror = Path.join(dir, "consumer.git")
    git!(dir, ["clone", "-q", "--bare", root, mirror])
    git!(root, ["remote", "add", "origin", mirror])
    root
  end

  defp raise!(root, dir, stub, opts \\ []) do
    PinRaise.run(
      root,
      "dep",
      [
        base: "main",
        prepare: false,
        worktrees: Path.join(dir, "wt"),
        env: [{"PIN_RAISE_STUB", stub}]
      ] ++
        opts
    )
  end

  defp items(root), do: root |> Inbox.items() |> Enum.filter(&(&1.key == @key))

  defp heads(mirror),
    do: git!(mirror, ["for-each-ref", "--format=%(refname:short)", "refs/heads"])

  defp short(sha), do: String.slice(sha, 0, 8)

  @tag scenario: "platform/FR-317/S1"
  test "a green raise is handed to the train", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, dep)
    mirror = Path.join(dir, "consumer.git")
    main = commit(root, "main")

    assert {:handed, %{target: target}} = raise!(root, dir, "0")
    assert target == dep.g

    branch = "train/pin-dep-" <> short(dep.g)
    assert heads(mirror) =~ branch
    assert git!(mirror, ["rev-list", "--count", "main.." <> branch]) == "1"

    assert git!(mirror, ["diff", "--name-only", "main", branch]) |> String.split("\n") ==
             ["mix.exs", "mix.lock"]

    assert git!(mirror, ["show", branch <> ":mix.exs"]) =~ ~s(ref: "#{dep.g}")
    assert git!(mirror, ["show", branch <> ":mix.lock"]) =~ dep.g
    refute git!(mirror, ["show", branch <> ":mix.exs"]) =~ dep.a

    assert git!(mirror, ["log", "-1", "--format=%B", branch]) =~
             "Pin-Raise: dep #{dep.a}..#{dep.g}"

    assert commit(root, "main") == main
    assert git!(root, ["show", "main:mix.exs"]) =~ dep.a
    assert items(root) == []
  end

  @tag scenario: "platform/FR-317/S2"
  test "a red precommit keeps the old pin and names the step", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, dep)
    mirror = Path.join(dir, "consumer.git")
    main = commit(root, "main")
    lane = "lane/pin-dep-" <> short(dep.g)

    assert {:failed, %{step: "precommit"}} = raise!(root, dir, "1:1 test failed")
    assert heads(mirror) == "main"
    assert commit(root, "main") == main
    assert git!(root, ["show", "main:mix.exs"]) =~ dep.a
    assert git!(root, ["show", "main:mix.lock"]) =~ dep.a
    assert git!(root, ["status", "--porcelain"]) == ""
    refute File.exists?(Path.join([dir, "wt", "pin-dep-" <> short(dep.g)]))
    assert commit(root, lane) == nil
    assert [item] = items(root)
    assert item.reason =~ dep.g
    assert item.reason =~ "precommit"
    assert item.reason =~ "1 test failed"

    assert {:failed, %{step: "precommit"}} = raise!(root, dir, "1:1 test failed")
    assert [again] = items(root)
    assert again.id == item.id

    assert {:handed, _} = raise!(root, dir, "0")
    assert items(root) == []
  end

  @tag scenario: "platform/FR-317/S4"
  test "a target that is not ahead or a pin that is not a ref is refused", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, dep)

    assert {:refused, message} = raise!(root, dir, "0", to: dep.x)
    assert message =~ dep.a
    assert message =~ "descendant"

    pathed = consumer!(Path.join(dir, "pathed"), dep, entry: ~s({:dep, path: "../dep"}))
    assert {:refused, message} = raise!(pathed, Path.join(dir, "pathed"), "0")
    assert message =~ "path:"
    assert message =~ "ref:"

    for r <- [root, pathed] do
      assert git!(r, ["worktree", "list", "--porcelain"]) |> String.split("worktree ") |> length() ==
               2

      assert git!(r, ["branch", "--list", "lane/pin-*"]) == ""
      assert items(r) == []
    end
  end

  @tag scenario: "platform/FR-317/S3"
  test "a consumer without an intake enqueues the lane", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, dep, intake: nil)
    mirror = Path.join(dir, "consumer.git")

    assert {:handed, _} = raise!(root, dir, "0")

    branch = "lane/pin-dep-" <> short(dep.g)
    assert [entry] = Gatehouse.OpenSpec.Land.queue(root)
    assert entry["branch"] == branch
    assert entry["head"] == commit(root, branch)
    assert git!(root, ["show", branch <> ":mix.exs"]) =~ ~s(ref: "#{dep.g}")
    assert heads(mirror) == "main"
  end

  @tag scenario: "platform/FR-317/S5"
  test "a dependency without green is raised to its main", %{dir: dir} do
    dep = dependency!(dir, green: false)
    root = consumer!(dir, dep)
    mirror = Path.join(dir, "consumer.git")

    assert {:handed, %{target: target}} = raise!(root, dir, "0")
    assert target == dep.m

    branch = "train/pin-dep-" <> short(dep.m)
    assert git!(mirror, ["show", branch <> ":mix.exs"]) =~ ~s(ref: "#{dep.m}")

    assert git!(mirror, ["log", "-1", "--format=%B", branch]) =~
             "Pin-Raise: dep #{dep.a}..#{dep.m}"
  end

  # The framework of `platform/FR-271/S5`: a bare remote with commits A and
  # G of `packages/lagrange_fixture`, `green` at G, and a product pinned to A
  # through `lagrange_source/1`.
  defp framework!(dir) do
    remote = Path.join(dir, "remote.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", remote])
    work = Path.join(dir, "framework")
    git!(dir, ["clone", "-q", remote, work])
    git!(work, ["config", "user.email", "f@example.com"])
    git!(work, ["config", "user.name", "F"])
    git!(work, ["config", "commit.gpgsign", "false"])
    package = Path.join(work, "packages/lagrange_fixture")

    write!(
      package,
      "mix.exs",
      ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|
    )

    [a, g] =
      for name <- ~w(a g) do
        write!(
          package,
          "lib/#{name}.ex",
          "defmodule LagrangeFixture.#{String.upcase(name)} do\nend\n"
        )

        git!(work, ["add", "-A"])
        git!(work, ["commit", "-q", "-m", name])
        commit(work, "HEAD")
      end

    git!(work, ["push", "-q", "origin", "#{g}:refs/heads/main", "#{g}:refs/heads/green"])
    %{url: remote, a: a, g: g}
  end

  @lagrange_source """
    defp lagrange_source(pin) do
      case System.get_env("LAGRANGE_PATH") do
        nil -> pin ++ [manager: :make, app: false, compile: false]
        path -> [path: path, manager: :make, app: false, compile: false]
      end
    end
  """

  defp product!(dir, fw) do
    root =
      repo!(dir, %{},
        config: ~s([land: [intake: "train/"]]),
        files: %{
          "mix.exs" => """
          defmodule Product.MixProject do
            use Mix.Project

            def project,
              do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["compile"]]]

            defp deps, do: [{:lagrange, lagrange_source(git: #{inspect(fw.url)}, ref: "#{fw.a}")}]

          #{@lagrange_source}end
          """,
          "mix.lock" =>
            ~s(%{\n  "lagrange": {:git, "#{fw.url}", "#{fw.a}", [ref: "#{fw.a}"]},\n}\n),
          ".gitignore" => "/deps\n/_build\n/tmp\n"
        }
      )

    mirror = Path.join(dir, "consumer.git")
    git!(dir, ["clone", "-q", "--bare", root, mirror])
    git!(root, ["remote", "add", "origin", mirror])
    root
  end

  # What `mix lagrange.upgrade SHA --json` does to a product with no
  # upgraders: the pin, the lock, the message file and its steps.
  defp upgrade(fw) do
    test = self()

    fn dir, sha, env ->
      send(test, {:upgrade, sha})
      exs = Path.join(dir, "mix.exs")
      File.write!(exs, String.replace(File.read!(exs), ~s(ref: "#{fw.a}"), ~s(ref: "#{sha}")))

      {out, 0} =
        System.cmd("mix", ["deps.update", "lagrange"], cd: dir, env: env, stderr_to_stdout: true)

      write!(
        dir,
        "tmp/lagrange_upgrade_message.txt",
        "Upgrade Lagrange to #{String.slice(sha, 0, 8)}\n"
      )

      steps =
        for step <- ~w(pin deps.update deps.get precommit message),
            do: %{"step" => step, "result" => "ok"}

      {out <> JSON.encode!(%{"steps" => steps}) <> "\n", 0}
    end
  end

  @tag scenario: "platform/FR-317/S6"
  test "a Lagrange pin is raised through the upgrade", %{dir: dir} do
    fw = framework!(dir)
    root = product!(dir, fw)
    mirror = Path.join(dir, "consumer.git")

    assert {:handed, %{target: target, steps: steps}} =
             PinRaise.run(root, "lagrange",
               base: "main",
               prepare: false,
               worktrees: Path.join(dir, "wt"),
               env: [{"LAGRANGE_PATH", nil}],
               upgrade: upgrade(fw)
             )

    assert target == fw.g
    assert_received {:upgrade, sha} when sha == fw.g

    branch = "train/pin-lagrange-" <> short(fw.g)

    assert git!(mirror, ["show", branch <> ":mix.exs"]) =~
             ~s|lagrange_source(git: #{inspect(fw.url)}, ref: "#{fw.g}")|

    assert git!(mirror, ["show", branch <> ":mix.lock"]) =~ fw.g
    assert git!(mirror, ["log", "-1", "--format=%B", branch]) =~ "Upgrade Lagrange to"

    assert git!(mirror, ["log", "-1", "--format=%B", branch]) =~
             "Pin-Raise: lagrange #{fw.a}..#{fw.g}"

    names = Enum.map(steps, & &1.step)
    assert Enum.take(names, -1) == ["hand"]
    assert Enum.find_index(names, &(&1 == "pin")) < Enum.find_index(names, &(&1 == "precommit"))
    refute "raise" in names
  end
end
