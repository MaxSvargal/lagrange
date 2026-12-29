defmodule LagrangeHost.DriftSummaryTest do
  @moduledoc "`deployment/FR-289/S1`: the drift summary names the tree it checked; `deployment/FR-033/S1`: the check finds the framework's roles; `deployment/FR-550/S1`: the summary describes one settled tree."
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

  describe "deployment/FR-550/S1" do
    @describetag scenario: "deployment/FR-550/S1"

    setup %{tmp_dir: dir} do
      tree = Path.join(dir, "tree")
      framework = Path.join(tree, "deps/lagrange")
      File.mkdir_p!(framework)
      File.mkdir_p!(Path.join(tree, "ops/ansible"))
      File.write!(Path.join(tree, ".gitignore"), "deps/\n")
      git(framework, ["init", "-b", "main", "-q"])
      pin = commit(framework, "f0")
      lock(tree, pin)
      git(tree, ["init", "-b", "main", "-q"])
      git(tree, ["add", "."])
      commit(tree, "t0")

      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)
      {:ok, tree: tree, framework: framework, bin: bin, out: Path.join(dir, "drift.json")}
    end

    test "a framework that moves during the check is checked again, and only that run counts",
         ctx do
      playbook(ctx, ~s(if [ "$n" = 1 ]; then move; finding old; else finding; fi))

      assert {_, 0} = summarize(ctx)
      head = head(ctx.framework)
      summary = ctx.out |> File.read!() |> JSON.decode!()
      assert %{"findings" => [], "failed" => 0} = summary
      assert %{"lagrange" => ^head, "lagrange_pin" => ^head} = summary
      assert summary["tree"] == head(ctx.tree)
      assert calls(ctx) == 2
    end

    test "a tree that moves during both checks keeps the summary of before", ctx do
      File.write!(ctx.out, "before")
      playbook(ctx, "move; finding old")

      assert {_, 0} = summarize(ctx)
      assert File.read!(ctx.out) == "before"
      assert calls(ctx) == 2
    end

    test "a framework behind its pin writes no summary", ctx do
      lock(ctx.tree, String.duplicate("a", 40))
      playbook(ctx, "finding old")

      assert {_, 0} = summarize(ctx)
      refute File.exists?(ctx.out)
      assert calls(ctx) == 2
    end

    test "a tree that stands still is checked once", ctx do
      playbook(ctx, "finding old")

      assert {_, 0} = summarize(ctx)
      assert %{"failed" => 1} = ctx.out |> File.read!() |> JSON.decode!()
      assert calls(ctx) == 1
    end
  end

  defp git(tree, args) do
    {out, 0} =
      System.cmd("git", ["-C", tree, "-c", "user.name=t", "-c", "user.email=t@t" | args],
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp commit(tree, message) do
    git(tree, ["commit", "-q", "--allow-empty", "-m", message])
    head(tree)
  end

  defp head(tree), do: git(tree, ["rev-parse", "HEAD"])

  defp lock(tree, pin) do
    File.write!(
      Path.join(tree, "mix.lock"),
      ~s(%{\n  "lagrange": {:git, "git@example.com:o/lagrange.git", "#{pin}", [ref: "#{pin}"]},\n}\n)
    )
  end

  # `body` runs on call `$n`: `move` commits a framework head and its pin, `finding [msg]` prints the result.
  defp playbook(ctx, body) do
    path = Path.join(ctx.bin, "ansible-playbook")

    File.write!(path, """
    #!/bin/sh
    echo x >> #{ctx.bin}/calls
    n=$(wc -l < #{ctx.bin}/calls | tr -d ' ')
    old=$(git -C #{ctx.framework} rev-parse HEAD)
    commit() { git -C "$1" -c user.name=t -c user.email=t@t commit -q -a --allow-empty -m "m$n"; }
    move() {
      commit #{ctx.framework}
      new=$(git -C #{ctx.framework} rev-parse HEAD)
      sed "s/$old/$new/g" #{ctx.tree}/mix.lock > #{ctx.bin}/lock
      cp #{ctx.bin}/lock #{ctx.tree}/mix.lock
      commit #{ctx.tree}
    }
    finding() {
      if [ -n "$1" ]; then host='"h":{"failed":true,"msg":"'$1'"}'; fi
      printf '{"plays":[{"tasks":[{"task":{"name":"r : t"},"hosts":{%s}}]}]}' "$host"
    }
    #{body}
    """)

    File.chmod!(path, 0o755)
  end

  defp calls(ctx),
    do: Path.join(ctx.bin, "calls") |> File.read!() |> String.split("\n", trim: true) |> length()

  defp summarize(ctx) do
    env = [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"LAGRANGE_DRIFT_HOST", "h"}]
    System.cmd("python3", ["-I", @script, ctx.tree, "ops/ansible/site.yml", ctx.out], env: env)
  end
end
