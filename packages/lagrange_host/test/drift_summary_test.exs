defmodule LagrangeHost.DriftSummaryTest do
  @moduledoc "`deployment/FR-289/S1`: the drift summary names the tree it checked; `deployment/FR-033/S1`: the check finds the framework's roles."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @script Path.join(LagrangeHost.package_roles(), "drift/files/product-drift-summarize")
  @ref "1f56d755b0000000000000000000000000000000"

  @tag scenario: "deployment/FR-289/S1"
  test "the summary holds the tree's commit and its Lagrange ref", %{tmp_dir: dir} do
    tree = Path.join(dir, "tree")
    File.mkdir_p!(tree)

    File.write!(
      Path.join(tree, "mix.lock"),
      ~s(%{\n  "lagrange": {:git, "git@example.com:o/lagrange.git", "#{@ref}", [ref: "#{@ref}"]},\n}\n)
    )

    git = fn args -> {_, 0} = System.cmd("git", ["-C", tree | args], stderr_to_stdout: true) end
    git.(["init", "-b", "main", "-q"])
    git.(["add", "mix.lock"])
    git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "t"])
    {head, 0} = System.cmd("git", ["-C", tree, "rev-parse", "HEAD"])

    result = Path.join(dir, "result.json")
    File.write!(result, ~s({"plays": []}))
    out = Path.join(dir, "drift.json")

    assert {_, 0} = System.cmd("python3", ["-I", @script, tree, "site.yml", out, result])

    summary = out |> File.read!() |> JSON.decode!()
    assert summary["tree"] == String.trim(head)
    assert summary["lagrange"] == @ref
  end

  @tag scenario: "deployment/FR-033/S1"
  test "the check hands Ansible the product's roles, the kernel's, then each package's", %{
    tmp_dir: dir
  } do
    tree = Path.join(dir, "tree")
    packages = Path.join(tree, "deps/lagrange/packages")
    roles = &Path.join([packages, &1, "priv/ansible/roles"])

    for package <- ["lagrange_storage", "lagrange_host", "lagrange_browser"] do
      File.mkdir_p!(roles.(package))
      File.write!(Path.join(roles.(package), "roles.exs"), "[]")
    end

    File.mkdir_p!(Path.join(packages, "gatehouse/lib"))
    File.mkdir_p!(Path.join(tree, "ops/ansible"))

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    playbook = Path.join(bin, "ansible-playbook")

    File.write!(playbook, """
    #!/bin/sh
    printf '{"plays":[{"tasks":[{"task":{"name":"r : t"},"hosts":{"h":{"failed":true,"msg":"%s"}}}]}]}' "$ANSIBLE_ROLES_PATH"
    """)

    File.chmod!(playbook, 0o755)
    out = Path.join(dir, "drift.json")
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"LAGRANGE_DRIFT_HOST", "h"}]

    assert {_, 0} =
             System.cmd("python3", ["-I", @script, tree, "ops/ansible/site.yml", out], env: env)

    assert [%{"msg" => msg}] = out |> File.read!() |> JSON.decode!() |> Map.fetch!("findings")

    assert String.split(msg, ":") == [
             Path.join(tree, "ops/ansible/roles"),
             roles.("lagrange_host"),
             roles.("lagrange_browser"),
             roles.("lagrange_storage")
           ]
  end
end
