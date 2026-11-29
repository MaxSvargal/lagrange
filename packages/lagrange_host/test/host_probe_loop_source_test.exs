# protects: `mix host.probe --loop` names the Lagrange revision a loop host was converged from against this repository's (deployment/FR-476)
defmodule LagrangeHost.HostProbeLoopSourceTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  @sudo """
  #!/bin/sh
  [ "$1" = "-n" ] && [ "$2" = "/usr/local/bin/lagrange-as" ] || exit 64
  shift 3
  exec env "HOME=$STUB_DIR" "PATH=$STUB_DIR/sys:/bin" "$@"
  """

  defp setup_host(dir, record) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    file = Path.join(dir, "lagrange-source")
    File.write!(file, record)

    File.write!(
      Path.join(root, "ops/ansible/inventory/group_vars/all/source.yml"),
      "lagrange_loop_source_file: #{file}\n"
    )

    sys = Path.join(dir, "sys")
    File.mkdir_p!(sys)

    for name <- ~w(sed head grep basename id env) do
      File.write!(Path.join(sys, name), "#!/bin/sh\nexec /usr/bin/#{name} \"$@\"\n")
      File.chmod!(Path.join(sys, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "sudo"))
    File.write!(Path.join(dir, "sudo/sudo"), @sudo)
    File.chmod!(Path.join(dir, "sudo/sudo"), 0o755)
    root
  end

  defp probe(dir, root) do
    runner = fn "ssh", [_target, command], opts ->
      System.cmd("sh", ["-c", command],
        env: [{"PATH", Path.join(dir, "sudo") <> ":/bin:/usr/bin"}, {"STUB_DIR", dir}],
        into: Keyword.fetch!(opts, :into),
        stderr_to_stdout: true
      )
    end

    File.cd!(root, fn ->
      capture_io(fn ->
        try do
          Mix.Tasks.Host.Probe.run(["--loop"], runner: runner)
        rescue
          Mix.Error -> :error
        end
      end)
    end)
  end

  defp here(root), do: LagrangeHost.Source.read(root, LagrangeHost.Source.checkout(), %{})

  @tag scenario: "deployment/FR-476/S1"
  test "a host converged from a branch", %{tmp_dir: dir} do
    host = String.duplicate("b", 40)
    root = setup_host(dir, "commit #{host}\nref fix\ntags all\n")
    %{commit: commit, ref: ref} = here(root)

    out = probe(dir, root)

    assert [row] = Regex.run(~r/^warn dev1:lagrange .*$/m, out), out
    assert row =~ host
    assert row =~ "fix"
    assert row =~ "#{commit} (#{ref})"
    assert row =~ "mix host.converge --check"
  end

  @tag scenario: "deployment/FR-476/S2"
  test "a host converged from this repository's revision", %{tmp_dir: dir} do
    root = setup_host(dir, "")
    %{commit: commit} = here(root)
    File.write!(Path.join(dir, "lagrange-source"), "commit #{commit}\nref other\ntags all\n")

    out = probe(dir, root)

    assert out =~ ~r/^ok dev1:lagrange #{commit} /m, out
  end
end
