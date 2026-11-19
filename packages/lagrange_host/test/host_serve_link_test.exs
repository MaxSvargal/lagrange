defmodule LagrangeHost.HostServeLinkTest do
  @moduledoc "`deployment/FR-404/S6`: `mix host.serve_link ROW` prints a served row's entry link from the loop host."
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag scenario: "deployment/FR-404/S6"
  @moduletag subject: "deployment/FR-404/S6"

  @fixture Path.expand("fixtures/loop_host", __DIR__)
  @link "https://shop.example.test/_lagrange/enter/#{String.duplicate("a1", 32)}\n"

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.cp_r!(@fixture, root)

    File.write!(Path.join(root, "ops/ansible/inventory/hosts.yml"), """
    all:
      hosts:
        dev:
          ansible_host: loop.example.test
          ansible_user: admin
      children:
        loop:
          hosts:
            dev:
    """)

    File.write!(Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml"), """
    lagrange_loop_group: loopers
    lagrange_loop_owner: {name: dev1, weekly_tokens: 1000000}
    lagrange_loop_repos:
      - {name: lagrange, branch: develop}
      - name: shop
        branch: main
        serve: {domain: shop.example.test, port: 4950, release: shop, migrate: "Shop.Release.migrate()"}
    lagrange_loop_claude_accounts:
      - {name: dev1}
    """)

    {:ok, root: root}
  end

  # Runs the task with a runner that records the ssh call and answers `status` with `output`.
  defp run(root, argv, status \\ 0, output \\ @link) do
    parent = self()

    runner = fn exe, args, opts ->
      send(parent, {:ran, exe, args})
      {Enum.into([output], opts[:into]), status}
    end

    Mix.Task.reenable("host.serve_link")

    capture_io(fn ->
      File.cd!(root, fn -> Mix.Tasks.Host.ServeLink.run(argv, runner: runner) end)
    end)
  end

  test "the link is read through sudo on the loop host and printed", %{root: root} do
    assert run(root, ["shop"]) == @link

    assert_received {:ran, "ssh",
                     [
                       "admin@loop.example.test",
                       "sudo -n /usr/local/sbin/lagrange-serve --link shop"
                     ]}

    script =
      LagrangeHost.package_roles()
      |> Path.join("loop_host/defaults/main.yml")
      |> YamlElixir.read_from_file!()
      |> Map.fetch!("lagrange_serve_script")

    assert script == "/usr/local/sbin/lagrange-serve"
  end

  test "a row with serve.name links by that name, given the row's name or the serve name",
       %{root: root} do
    File.write!(Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml"), """
    lagrange_loop_group: loopers
    lagrange_loop_owner: {name: dev1, weekly_tokens: 1000000}
    lagrange_loop_repos:
      - name: lagrange
        branch: main
        serve: {name: lagrange-console, domain: console.example.test, port: 4960, release: lagrange_console, migrate: "LagrangeConsole.Release.migrate()"}
    lagrange_loop_claude_accounts:
      - {name: dev1}
    """)

    for arg <- ["lagrange", "lagrange-console"] do
      run(root, [arg])

      assert_received {:ran, "ssh",
                       [
                         "admin@loop.example.test",
                         "sudo -n /usr/local/sbin/lagrange-serve --link lagrange-console"
                       ]}
    end
  end

  test "a row that serves nothing, a bad name, a missing row or an unknown option connects nowhere",
       %{root: root} do
    for {argv, said} <- [
          {["x;y"], "x;y"},
          {["lagrange"], "lagrange"},
          {["nope"], "shop"},
          {[], "usage"},
          {["shop", "extra"], "usage"},
          {["--hots", "dev", "shop"], "--hots"}
        ] do
      error = assert_raise Mix.Error, fn -> run(root, argv) end
      assert Exception.message(error) =~ said, inspect(argv)
      refute_received {:ran, _, _}
    end
  end

  test "a failed remote command raises with its status", %{root: root} do
    error =
      assert_raise Mix.Error, fn ->
        run(root, ["shop"], 2, "lagrange-serve: row shop has no entry link yet\n")
      end

    assert Exception.message(error) =~ "exited 2"
  end
end
