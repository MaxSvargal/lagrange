# protects: a converged loop host ends with the loop probe's rows printed and a signed-out agent CLI leaves the converge at exit 0, while a converge that stopped runs no probe and a check run touches no account (deployment/FR-251, design D8, task 4.3)
defmodule LagrangeHost.HostConvergeLoopProbeTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp root(dir) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    config = LagrangeHost.load(root)

    derived =
      LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])

    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  # A remote that answers every account with a signed-out agent CLI and nothing else wrong.
  defp remote(test) do
    fn "ssh", [_target, command], _opts ->
      send(test, {:remote, command})

      rows =
        for acct <- ["dev1", "dev2"], into: "" do
          "ok #{acct}:uv 0.10.9\nfail #{acct}:agent-cli:#{acct} the agent CLI account #{acct} is signed out\n"
        end

      {rows, 0}
    end
  end

  defp converge(root, argv, status) do
    test = self()

    File.cd!(root, fn ->
      out =
        capture_io(fn ->
          result =
            try do
              Mix.Tasks.Host.Converge.run(argv,
                tools: fn _, _ -> :ok end,
                runner: fn _exe, _args, _opts -> {"", status} end,
                remote_runner: remote(test),
                dirs: [LagrangeHost.package_roles()]
              )

              :ok
            rescue
              e in Mix.Error -> {:error, e.message}
            end

          send(test, {:result, result})
        end)

      receive do
        {:result, result} -> {out, result}
      end
    end)
  end

  test "a signed-out agent CLI prints a fail row and the converge still exits 0", %{tmp_dir: dir} do
    {out, result} = converge(root(dir), [], 0)

    assert result == :ok, out
    assert out =~ ~r/^ok converge converged/m
    assert out =~ ~r/^fail dev1:agent-cli:dev1 /m, out
    assert out =~ "next: sudo -u dev1 -i claude /login", out
    assert_received {:remote, _}
  end

  test "a converge that failed runs no probe and still fails", %{tmp_dir: dir} do
    {_out, result} = converge(root(dir), [], 2)

    assert {:error, _} = result
    refute_received {:remote, _}
  end

  test "a check run reads no account", %{tmp_dir: dir} do
    {_out, result} = converge(root(dir), ["--check"], 0)

    assert result == :ok
    refute_received {:remote, _}
  end

  test "a prepush repository asks the probe for its nightly proof's units", %{tmp_dir: dir} do
    root = root(dir)
    vars = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

    File.write!(
      vars,
      String.replace(File.read!(vars), "branch: develop}", "branch: develop, prepush: true}")
    )

    {_out, :ok} = converge(root, [], 0)

    assert_received {:remote, command}
    assert command =~ "proof|lagrange|/srv/git/lagrange.git"
  end

  describe "the proof row of probe-loop.sh" do
    @mirror "/srv/git/lagrange.git"
    @exec "ExecStart=-/usr/local/bin/lagrange-green /srv/git/lagrange.git /usr/local/bin/lagrange-prepush lagrange\n"

    # The account's user units under `dir`, and a `systemctl` that answers
    # `show` from them as the user manager does, one block per unit.
    defp units(dir, service, linked?) do
      user = Path.join(dir, "units")
      File.mkdir_p!(Path.join(user, "timers.target.wants"))

      if service,
        do: File.write!(Path.join(user, "lagrange-green-full.service"), "[Service]\n" <> service)

      if linked?,
        do:
          File.ln_s!(
            "../lagrange-green-full.timer",
            Path.join(user, "timers.target.wants/lagrange-green-full.timer")
          )

      bin = Path.join(dir, "bin")
      File.mkdir_p!(bin)

      File.write!(Path.join(bin, "systemctl"), """
      #!/bin/sh
      printf '%s\\n' "$*" >> #{bin}/systemctl.calls
      svc=#{user}/lagrange-green-full.service
      if [ -f "$svc" ]; then
        echo LoadState=loaded
        sed -n 's/^ExecStart=-\\{0,1\\}\\(.*\\)/ExecStart={ path=x ; argv[]=\\1 ; ignore_errors=yes }/p' "$svc"
      else
        echo LoadState=not-found
        echo ExecStart=
      fi
      echo
      echo LoadState=loaded
      printf 'Wants='; ls #{user}/timers.target.wants | tr '\\n' ' '; echo
      """)

      File.chmod!(Path.join(bin, "systemctl"), 0o755)
      bin
    end

    defp proof(bin) do
      script = File.read!(Path.join(LagrangeHost.priv(), "bin/probe-loop.sh"))
      path = bin <> ":" <> System.get_env("PATH")

      {out, 0} =
        System.cmd(
          "sh",
          ["-c", script, "probe", "dev1", "1", "5432", "proof|lagrange|#{@mirror}"],
          env: [{"PATH", path}, {"XDG_RUNTIME_DIR", bin}]
        )

      assert [_one] =
               String.split(File.read!(Path.join(bin, "systemctl.calls")), "\n", trim: true)

      out
    end

    test "a service on the right mirror with its timer linked is ok", %{tmp_dir: dir} do
      assert proof(units(dir, @exec, true)) =~ ~r/^ok dev1:proof:lagrange /m
    end

    test "a service on another mirror fails naming both mirrors", %{tmp_dir: dir} do
      other = String.replace(@exec, "/srv/git/lagrange.git", "/tmp/x/mirror.git")
      out = proof(units(dir, other, true))
      assert out =~ ~r/^fail dev1:proof:lagrange /m
      assert out =~ "/tmp/x/mirror.git"
      assert out =~ @mirror
    end

    test "a missing service fails", %{tmp_dir: dir} do
      assert proof(units(dir, nil, true)) =~ ~r/^fail dev1:proof:lagrange .*absent/m
    end

    test "a service with no timer linked is ok and says the schedule is empty", %{tmp_dir: dir} do
      assert proof(units(dir, @exec, false)) =~
               ~r/^ok dev1:proof:lagrange .*lagrange_loop_green_full_schedule is empty/m
    end
  end
end
