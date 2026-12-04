defmodule LagrangeHost.HandDeployTest do
  @moduledoc "`deploy.sh --push` from a product checkout (`deployment/FR-1514`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @deploy Path.join(LagrangeHost.priv(), "bin/deploy.sh")

  @ssh ~S"""
  #!/bin/sh
  case "$2" in
  *sudo\ -n\ -l\ true*)
    echo "probe" >>"$ORDER_LOG"
    exit "${PROBE_STATUS:-0}"
    ;;
  *'deploy.sh" --host '*)
    cat >"$REMOTE_LOG.framework.bundle"
    printf '%s\n%s\n' "$1" "$2" >"$REMOTE_LOG"
    echo "ssh run" >>"$ORDER_LOG"
    ;;
  *)
    cat >"$REMOTE_LOG.bundle"
    echo "ssh checkout" >>"$ORDER_LOG"
    ;;
  esac
  """

  @mix ~S"""
  #!/bin/sh
  printf '%s\n' "$*" >>"$CONVERGE_LOG"
  echo converge >>"$ORDER_LOG"
  [ -z "${FAIL_CONVERGE:-}" ] || { echo "TASK [prewarm : build the set] failed" >&2; exit 2; }
  """

  setup %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    framework = Path.join(repo, "deps/lagrange")
    bin = Path.join(dir, "bin")
    File.mkdir_p!(framework)
    File.mkdir_p!(bin)
    File.write!(Path.join(repo, ".gitignore"), "/deps/\n")
    File.write!(Path.join(repo, "mix.exs"), "# app\n")
    File.write!(Path.join(framework, "mix.exs"), "# framework\n")

    framework_head = commit!(framework)

    File.write!(
      Path.join(repo, "mix.lock"),
      ~s(%{\n  "lagrange": {:git, "https://example.invalid/lagrange.git", "#{framework_head}", [ref: "#{framework_head}"]},\n}\n)
    )

    head = commit!(repo)

    for {name, body} <- [ssh: @ssh, mix: @mix] do
      File.write!(Path.join(bin, "#{name}"), body)
      File.chmod!(Path.join(bin, "#{name}"), 0o755)
    end

    %{
      repo: repo,
      framework: framework,
      head: head,
      framework_head: framework_head,
      log: Path.join(dir, "remote.log"),
      order: Path.join(dir, "order.log"),
      converged: Path.join(dir, "converge.log"),
      bin: bin
    }
  end

  @tag scenario: "deployment/FR-1514/S1"
  test "a changed tree is refused with its files named and nothing is run", ctx do
    File.write!(Path.join(ctx.repo, "notes.txt"), "draft\n")
    File.write!(Path.join(ctx.repo, "mix.exs"), "# changed\n")

    {out, status} = deploy(ctx)

    assert status != 0
    assert out =~ "notes.txt"
    assert out =~ "mix.exs"
    refute File.exists?(ctx.order)
  end

  @tag scenario: "deployment/FR-1514/S2"
  test "a clean tree sends exactly HEAD and the pinned framework after the converge", ctx do
    assert {_, 0} = deploy(ctx)

    assert lines(ctx.order) == ["probe", "converge", "ssh checkout", "ssh run"]

    [target, command] = ctx.log |> File.read!() |> String.split("\n", parts: 2)
    assert target == "op@host.invalid"
    assert command =~ "LAGRANGE_PRODUCT=demo"
    assert command =~ ~s(deploy.sh" --host #{ctx.head})
    assert git!(ctx.repo, ["bundle", "list-heads", ctx.log <> ".bundle"]) == "#{ctx.head} HEAD"

    assert git!(ctx.framework, ["bundle", "list-heads", ctx.log <> ".framework.bundle"]) ==
             "#{ctx.framework_head} HEAD"

    assert File.read!(ctx.converged) =~
             "host.converge --host demo-prod -- --tags runtime,accounts_env"
  end

  @tag scenario: "deployment/FR-1514/S2"
  test "a framework checkout off the pin is refused before anything is sent", ctx do
    File.write!(Path.join(ctx.framework, "moved.txt"), "ahead\n")
    git!(ctx.framework, ["add", "."])
    git!(ctx.framework, ["commit", "-q", "-m", "two"])

    {out, status} = deploy(ctx)

    assert status != 0
    assert out =~ "is not at #{ctx.framework_head}"
    refute File.exists?(ctx.order)
  end

  @tag scenario: "deployment/FR-1514/S3"
  test "a target with no root converges nothing and the deploy goes on", ctx do
    {out, 0} = deploy(ctx, [{"PROBE_STATUS", "1"}])

    assert lines(ctx.order) == ["probe", "ssh checkout", "ssh run"]
    refute File.exists?(ctx.converged)
    assert out =~ "op@host.invalid has no root there"
  end

  @tag scenario: "deployment/FR-1514/S4"
  test "a failed converge sends nothing", ctx do
    {out, status} = deploy(ctx, [{"FAIL_CONVERGE", "1"}])

    assert status != 0
    assert out =~ "did not converge"
    assert out =~ "TASK [prewarm : build the set] failed"
    assert lines(ctx.order) == ["probe", "converge"]
    refute File.exists?(ctx.log <> ".bundle")
  end

  defp deploy(ctx, extra \\ []) do
    env =
      extra ++
        [
          {"LAGRANGE_PRODUCT", "demo"},
          {"LAGRANGE_PUSH_TAGS", "runtime,accounts_env"},
          {"LAGRANGE_HOST", "demo-prod"},
          {"LAGRANGE_PRODUCT_ROOT", ctx.repo},
          {"PATH", "#{ctx.bin}:#{System.get_env("PATH")}"},
          {"REMOTE_LOG", ctx.log},
          {"ORDER_LOG", ctx.order},
          {"CONVERGE_LOG", ctx.converged}
        ]

    System.cmd("bash", [@deploy, "--push", "op@host.invalid"],
      cd: ctx.repo,
      env: env,
      stderr_to_stdout: true
    )
  end

  defp lines(path), do: path |> File.read!() |> String.split("\n", trim: true)

  defp commit!(dir) do
    git!(dir, ["init", "-q"])
    git!(dir, ["add", "."])
    git!(dir, ["commit", "-q", "-m", "one"])
    git!(dir, ["rev-parse", "HEAD"])
  end

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t.invalid" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    String.trim(out)
  end
end
