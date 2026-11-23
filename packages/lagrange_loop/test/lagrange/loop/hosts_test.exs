defmodule Lagrange.Loop.HostsTest do
  use ExUnit.Case, async: true

  import Lagrange.Loop.Case, only: [repo!: 3, tasks: 1]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.Hosts

  @origin "git@example.test:acme/shop.git"

  defp clone!(dir, name) do
    root = repo!(Path.join(dir, name), %{"x" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    {_, 0} = System.cmd("git", ["-C", root, "remote", "add", "origin", @origin])
    root
  end

  defp env(dir), do: [env: %{"XDG_CONFIG_HOME" => Path.join(dir, "config")}]

  defp snapshot(root) do
    for path <- Path.wildcard(Path.join(root, "**"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, File.read!(path)}
  end

  @tag scenario: "coding-loop/FR-404/S1"
  test "a host is recorded outside the product", %{tmp_dir: dir} do
    root = clone!(dir, "a")
    before = snapshot(root)

    assert :ok =
             Hosts.add(root, "main", "dev@example.test", "/srv/p", env(dir) ++ [default: true])

    file = Hosts.file(env(dir)[:env])
    assert Map.keys(JSON.decode!(File.read!(file))["products"]) == [@origin]

    assert [
             %{
               "name" => "main",
               "ssh" => "dev@example.test",
               "dir" => "/srv/p",
               "default" => true
             }
           ] =
             Hosts.list(root, env(dir))

    assert snapshot(root) == before
  end

  @tag scenario: "coding-loop/FR-404/S2"
  test "two clones share their hosts", %{tmp_dir: dir} do
    :ok = Hosts.add(clone!(dir, "a"), "main", "dev@example.test", "/srv/p", env(dir))

    assert [%{"name" => "main"}] = Hosts.list(clone!(dir, "b"), env(dir))
  end

  @tag scenario: "coding-loop/FR-404/S3"
  test "a host's state is reported, not guessed", %{tmp_dir: dir} do
    root = clone!(dir, "a")

    for {name, ssh} <- [{"r", "r@h"}, {"n", "n@h"}, {"u", "u@h"}],
        do: :ok = Hosts.add(root, name, ssh, "/srv/p", env(dir))

    probe = %{
      "lagrange" => "0.1.0",
      "clis" => %{"claude" => "2.1.0"},
      "seats" => 2,
      "staging" => "stage"
    }

    answers = %{
      "r@h" => {"Compiling 1 file\n" <> JSON.encode!(probe) <> "\n", 0},
      "n@h" => {"** (Mix) The task \"lagrange.loop\" could not be found\n", 1},
      "u@h" => {"ssh: connect to host h port 22: Connection refused\nmore\n", 255}
    }

    cmd = fn "ssh", args ->
      assert ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", target, line] = args
      assert line == "cd '/srv/p' && mix lagrange.loop hosts probe"
      answers[target]
    end

    by = Map.new(Hosts.check(root, nil, env(dir) ++ [host_cmd: cmd]), &{&1["name"], &1})

    assert %{"state" => "ready", "probe" => ^probe} = by["r"]
    assert %{"state" => "no_loop", "install" => "mix lagrange.host.playbook"} = by["n"]
    assert by["u"]["state"] == "unreachable"
    assert by["u"]["detail"] == "ssh: connect to host h port 22: Connection refused"
  end

  @tag scenario: "coding-loop/FR-404/S4"
  test "no secret reaches the file", %{tmp_dir: dir} do
    root = clone!(dir, "a")

    assert {:error, reason} = Hosts.add(root, "main", "user:secret@host", "/srv/p", env(dir))
    assert reason =~ "SSH key"
    assert reason =~ "SSH config"
    refute File.exists?(Hosts.file(env(dir)[:env]))
  end

  @tag scenario: "coding-loop/FR-703/S2"
  test "a name resolves through the hosts file", %{tmp_dir: dir} do
    root = clone!(dir, "a")
    :ok = Hosts.add(root, "server", "dev@10.0.0.5", "/srv/p", env(dir))

    File.write!(
      Path.join(root, ".gatehouse.exs"),
      ~s([handback: [host: "server", path: "/srv/p"]])
    )

    Gatehouse.Config.put_scoped(:env, %{
      "XDG_CONFIG_HOME" => Path.join(dir, "config"),
      "LAGRANGE_HOSTS" => nil,
      "GATEHOUSE_HEAVY_SEATS" => Path.join(dir, "none.exs"),
      "GATEHOUSE_LOCAL_ONLY" => nil
    })

    assert [%{name: "server", host: "dev@10.0.0.5"}] = Gatehouse.HeavyRun.Remote.seats(root)
    refute File.read!(Path.join(root, ".gatehouse.exs")) =~ "10.0.0.5"

    assert {:unknown, line} = Gatehouse.Hosts.target(root, "other", env(dir)[:env])
    assert line =~ "mix lagrange.loop hosts add other SSH_TARGET --dir PATH"
  end
end
