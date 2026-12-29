defmodule Ops.AnsibleLintScriptTest do
  @moduledoc """
  `ops/scripts/ansible-lint.sh` prints what ansible-lint found and nothing of
  the collection install that may precede it: the gate reads every line it
  prints as a finding or a failure.
  """
  # guards: ops/scripts/ansible-lint.sh, the collection install output never reaches the gate's findings
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../..", __DIR__)

  @uv """
  #!/bin/sh
  case "$*" in
    *ansible-galaxy*)
      [ -z "$STUB_GALAXY_FAIL" ] || { echo "ERROR: galaxy is down"; exit 1; }
      while [ "$1" != "-p" ]; do shift; done
      mkdir -p "$2"
      echo "community.general:10.7.0 was installed successfully"
      ;;
    *ansible-lint*)
      echo "lint-ran"
      ;;
  esac
  """

  setup %{tmp_dir: dir} do
    script = Path.join(dir, "ops/scripts/ansible-lint.sh")
    ansible = Path.join(dir, "packages/lagrange_host/priv/ansible")
    bin = Path.join(dir, "bin")

    for d <- [
          Path.dirname(script),
          Path.join(ansible, "roles"),
          bin,
          Path.join(dir, "packages/lagrange_host/priv/bin")
        ],
        do: File.mkdir_p!(d)

    File.cp!(Path.join(@root, "ops/scripts/ansible-lint.sh"), script)
    File.chmod!(script, 0o755)
    File.write!(Path.join(ansible, "requirements.yml"), "collections: []\n")
    File.write!(Path.join(ansible, "tools.pin"), "ANSIBLE_CORE=1\nANSIBLE_LINT=1\n")

    File.cp!(
      Path.join(@root, "packages/lagrange_host/priv/bin/pins.sh"),
      Path.join(dir, "packages/lagrange_host/priv/bin/pins.sh")
    )

    File.write!(Path.join(bin, "uv"), @uv)
    File.chmod!(Path.join(bin, "uv"), 0o755)

    %{script: script, bin: bin}
  end

  defp run(script, bin, env \\ []) do
    System.cmd(script, [],
      stderr_to_stdout: true,
      env: [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"TMPDIR", Path.dirname(bin)},
        {"HOME", Path.dirname(bin)},
        {"XDG_CACHE_HOME", nil} | env
      ]
    )
  end

  @tag scenario: "testing/FR-1260/S1"
  test "a fresh collection install prints none of its lines", %{script: script, bin: bin} do
    assert {out, 0} = run(script, bin)
    assert out =~ "lint-ran"
    refute out =~ "installed successfully"
  end

  @tag scenario: "testing/FR-1260/S2"
  test "a failed collection install prints why and fails", %{script: script, bin: bin} do
    assert {out, 2} = run(script, bin, [{"STUB_GALAXY_FAIL", "1"}])
    assert out =~ "galaxy is down"
  end

  @tag scenario: "testing/FR-1599/S1"
  test "a tree with no collections lints from the kept ones while Galaxy is down", ctx do
    collections = Path.join(ctx.tmp_dir, "packages/lagrange_host/priv/ansible/.collections")
    assert {_, 0} = run(ctx.script, ctx.bin)

    for old <- [fn -> File.rm!(collections) end, fn -> stale!(collections) end] do
      old.()
      assert {out, 0} = run(ctx.script, ctx.bin, [{"STUB_GALAXY_FAIL", "1"}])
      assert out =~ "lint-ran"
      assert {:ok, _kept} = File.read_link(collections)
    end
  end

  defp stale!(collections) do
    File.rm!(collections)
    File.mkdir_p!(collections)
    File.write!(Path.join(collections, ".requirements.sha256"), "old")
  end
end
