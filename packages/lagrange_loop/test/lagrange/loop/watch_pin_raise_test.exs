# protects: coding-loop/FR-625 the watch raises an after_green_main pin once
# its dependency's target moves past it.
# protects: coding-loop/FR-626 a manual pin is reported with its lag and
# never raised.
# protects: coding-loop/FR-10014 an after_main pin follows its dependency's
# main on every move.
# protects: coding-loop/FR-10015 a pin behind its target for over an hour
# alerts.
defmodule Lagrange.Loop.WatchPinRaiseTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, PinRaise, Status}

  @internal "u@a:/srv/git/"

  setup %{dir: dir} do
    Gatehouse.Config.put_scoped(:env, %{
      "LAGRANGE_ESTATE" => nil,
      "XDG_CONFIG_HOME" => Path.join(dir, "xdg")
    })

    Gatehouse.Config.put_scoped(:estate_host_copy, Path.join(dir, "etc/platform.exs"))
    :ok
  end

  # A bare fixture dependency `name` under `dir` with commits A, C1, C2 and
  # C3 on `main`, C1 committed `age` seconds ago and C2, C3 now, a side commit
  # X that descends from none, and `green` at C1.
  defp dependency!(dir, name \\ "dep", age \\ 0) do
    work = Path.join(dir, name <> "-work")
    File.mkdir_p!(work)
    git!(work, ["init", "-q", "-b", "main"])
    git!(work, ["config", "user.email", "d@example.com"])
    git!(work, ["config", "user.name", "D"])
    git!(work, ["config", "commit.gpgsign", "false"])
    date = [{"GIT_COMMITTER_DATE", "#{System.os_time(:second) - age} +0000"}]

    [a | c] =
      for n <- ~w(a c1 c2 c3) do
        write!(work, n, n)
        git!(work, ["add", "-A"])
        git!(work, ["commit", "-q", "-m", n], if(n == "c1", do: date, else: []))
        commit(work, "HEAD")
      end

    git!(work, ["checkout", "-q", "--orphan", "side"])
    write!(work, "x", "x")
    git!(work, ["add", "-A"])
    git!(work, ["commit", "-q", "-m", "x"])
    x = commit(work, "HEAD")

    bare = Path.join(dir, name <> ".git")
    git!(dir, ["clone", "-q", "--bare", work, bare])
    green!(%{bare: bare}, hd(c))
    %{name: name, bare: bare, a: a, c: c, x: x}
  end

  defp green!(dep, sha), do: git!(dep.bare, ["update-ref", "refs/heads/green", sha])

  defp entry(dep),
    do:
      ~s({:#{dep.name}, git: "#{@internal}#{dep.name}.git", ref: "#{dep.a}", ) <>
        "manager: :make, app: false, compile: false}"

  defp lock_line(dep, sha),
    do: ~s(  "#{dep.name}": {:git, "#{@internal}#{dep.name}.git", "#{sha}", [ref: "#{sha}"]},\n)

  defp mix_exs(deps),
    do: """
    defmodule Consumer.MixProject do
      use Mix.Project

      def project,
        do: [app: :consumer, version: "0.1.0", deps: deps(), aliases: [precommit: &precommit/1]]

      defp deps, do: [#{Enum.map_join(deps, ", ", &entry/1)}]

      defp precommit(_) do
        [code | output] = String.split(System.get_env("PIN_RAISE_STUB", "0"), ":", parts: 2)
        IO.puts(Enum.join(output))
        if code != "0", do: exit({:shutdown, String.to_integer(code)})
      end
    end
    """

  # The consumer `product` pinning each of `deps` at its A with a bare mirror
  # as `origin`, and an estate marking each pin in its mode of `modes`.
  defp consumer!(dir, deps, modes) do
    root =
      repo!(dir, %{},
        files: %{
          "mix.exs" => mix_exs(deps),
          "mix.lock" => "%{\n" <> Enum.map_join(deps, &lock_line(&1, &1.a)) <> "}\n",
          ".gitignore" => "/deps\n/_build\n/tmp\n"
        }
      )

    mirror = Path.join(dir, "consumer.git")
    git!(dir, ["clone", "-q", "--bare", root, mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["config", "url.#{dir}/.insteadOf", @internal])

    file = Path.join(dir, "platform.exs")
    pins = Enum.map_join(modes, ", ", fn {dep, mode} -> "#{dep}: [raise: :#{mode}]" end)
    repos = Enum.map_join(deps, ",\n", &~s(    "#{&1.name}" => [role: :library, host: "dev1"]))

    File.write!(file, """
    %{
      version: 1,
      hosts: %{"dev1" => [address: "a", user: "u"]},
      repos: %{
    #{repos},
        "product" => [role: :product, pins: [#{pins}]]
      }
    }
    """)

    env = Gatehouse.Config.override(:env)
    Gatehouse.Config.put_scoped(:env, Map.put(env, "LAGRANGE_ESTATE", file))
    root
  end

  defp git_env(dir),
    do: [
      {"GIT_CONFIG_COUNT", "1"},
      {"GIT_CONFIG_KEY_0", "url.#{dir}/.insteadOf"},
      {"GIT_CONFIG_VALUE_0", @internal}
    ]

  defp raises do
    receive do
      {:started, "raise", [dep], o} -> [{dep, o[:to]} | raises()]
    after
      0 -> []
    end
  end

  defp short(sha), do: String.slice(sha, 0, 8)

  defp item(root, key), do: Enum.filter(Inbox.items(root), &(&1.key == key))

  @tag scenario: "coding-loop/FR-625/S1"
  test "a moved green starts one raise", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, [dep], dep: :after_green_main)
    [g | _] = dep.c

    decision = tick(root)
    assert raises() == [{"dep", g}]
    assert decision.pin_raise.started == [{"dep", g}]

    tick(root)
    assert raises() == []
  end

  @tag scenario: "coding-loop/FR-625/S2"
  test "a red target is not raised again and the next one is", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, [dep], dep: :after_green_main)
    [g, g2 | _] = dep.c

    Inbox.open(root, %{
      kind: "question",
      addressee: "orchestrator",
      reason: "raising dep to #{g} failed at precommit",
      key: "pin-raise:dep",
      data: %{"dep" => "dep", "target" => g, "step" => "precommit"}
    })

    tick(root)
    assert raises() == []

    green!(dep, g2)
    tick(root)
    assert raises() == [{"dep", g2}]
  end

  @tag scenario: "coding-loop/FR-625/S3"
  test "a target that moved during a raise is raised once after it", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, [dep], dep: :after_green_main)
    [g, g2, g3] = dep.c

    tick(root)
    assert raises() == [{"dep", g}]
    green!(dep, g2)
    tick(root)
    green!(dep, g3)
    assert raises() == []

    assert {:failed, %{step: "precommit"}} =
             PinRaise.run(root, "dep",
               to: g,
               base: "main",
               prepare: false,
               worktrees: Path.join(dir, "wt"),
               env: [{"PIN_RAISE_STUB", "1:red"} | git_env(dir)]
             )

    tick(root)
    assert raises() == [{"dep", g3}]
  end

  @tag scenario: "coding-loop/FR-625/S4"
  test "nothing to raise, or a failed read", %{dir: dir} do
    for row <- ~w(at side unread) do
      dir = Path.join(dir, row)
      dep = dependency!(dir)
      root = consumer!(dir, [dep], dep: :after_green_main)

      case row do
        "at" -> green!(dep, dep.a)
        "side" -> green!(dep, dep.x)
        "unread" -> File.rm_rf!(dep.bare)
      end

      for _ <- 1..2 do
        decision = tick(root)
        assert raises() == [], row

        if row == "unread" do
          assert [reason] = decision.pin_raise.reasons
          assert reason =~ "pin dep"
          assert reason =~ "could not be read"
        else
          assert decision.pin_raise.reasons == [], row
        end
      end
    end
  end

  @tag scenario: "coding-loop/FR-626/S1"
  test "a manual pin behind green", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, [dep], dep: :manual)
    green!(dep, List.last(dep.c))

    tick(root)
    tick(root)
    assert raises() == []

    report = Status.report(root)
    assert report =~ "pin dep: #{short(dep.a)}, 3 commits behind green"
    assert report =~ "(manual)"
  end

  @tag scenario: "coding-loop/FR-626/S2"
  test "the JSON status holds the pins", %{dir: dir} do
    dep = dependency!(dir)
    dep2 = dependency!(dir, "dep2")
    root = consumer!(dir, [dep, dep2], dep: :manual, dep2: :after_green_main)
    green!(dep, List.last(dep.c))
    [g2 | _] = dep2.c

    Inbox.open(root, %{
      kind: "question",
      addressee: "orchestrator",
      reason: "raising dep2 to #{g2} failed at precommit",
      key: "pin-raise:dep2",
      data: %{"dep" => "dep2", "target" => g2, "step" => "precommit"}
    })

    tick(root)
    assert raises() == []

    json = Status.json(root, Lagrange.Loop.HostProfile.load!(root))
    pins = JSON.decode!(JSON.encode!(json))["pins"]
    assert [manual, raised] = pins

    assert %{
             "dep" => "dep",
             "pinned" => a,
             "target_ref" => "green",
             "behind" => 3,
             "mode" => "manual"
           } = manual

    assert a == dep.a
    assert manual["target"] == List.last(dep.c)
    assert is_binary(manual["read_at"])

    assert %{"dep" => "dep2", "mode" => "after_green_main", "failed_step" => "precommit"} =
             raised

    assert raised["target"] == g2
    assert raised["behind"] == 1
  end

  @tag scenario: "coding-loop/FR-10014/S3"
  test "the watch raises an after_main pin to main, not green", %{dir: dir} do
    dep = dependency!(dir)
    root = consumer!(dir, [dep], dep: :after_main)

    tick(root)
    assert raises() == [{"dep", List.last(dep.c)}]
  end

  @tag scenario: "coding-loop/FR-10015/S1"
  test "a pin behind for two hours alerts", %{dir: dir} do
    dep = dependency!(dir, "dep", 2 * 3600 + 300)
    root = consumer!(dir, [dep], dep: :after_main)
    m = List.last(dep.c)

    tick(root)
    assert [item] = item(root, "pin-lag:dep")
    assert item.reason =~ dep.a
    assert item.reason =~ m
    assert item.reason =~ "2 h"
    assert Status.report(root) =~ "behind for 2 h"
  end

  @tag scenario: "coding-loop/FR-10015/S2"
  test "a fresh lag or a raised pin closes nothing open", %{dir: dir} do
    fresh = dependency!(Path.join(dir, "fresh"), "dep", 20 * 60)
    root = consumer!(Path.join(dir, "fresh"), [fresh], dep: :after_main)
    tick(root)
    assert item(root, "pin-lag:dep") == []

    dir = Path.join(dir, "raised")
    dep = dependency!(dir, "dep", 2 * 3600 + 300)
    root = consumer!(dir, [dep], dep: :after_main)
    m = List.last(dep.c)
    tick(root)
    assert [_] = item(root, "pin-lag:dep")

    write!(root, "mix.exs", String.replace(mix_exs([dep]), dep.a, m))
    write!(root, "mix.lock", "%{\n" <> lock_line(dep, m) <> "}\n")
    git!(root, ["commit", "-q", "-am", "raise dep"])
    git!(root, ["push", "-q", "origin", "main"])

    tick(root)
    assert item(root, "pin-lag:dep") == []
  end
end
