# protects: deployment/FR-2639 every VM lagrange-as starts and every login shell of a loop host runs with scheduler
# busy-wait off, an operator's own +sbwt kept and the flags never doubled.
defmodule LagrangeHost.LoopHostBusyWaitTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @quiet "+sbwt none +sbwtdcpu none +sbwtdio none"
  @as Path.join(LagrangeHost.package_roles(), "toolchain/templates/lagrange-as.j2")
  @role Path.join(LagrangeHost.priv(), "ansible/roles/loop_host")
  @login Path.join(@role, "files/lagrange-busy-wait.sh")

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    helper = Path.join(bin, "lagrange-as")

    @as
    |> File.read!()
    |> String.replace("{{ lagrange_mise_data }}", "/opt/shared/mise")
    |> String.replace("{{ lagrange_mise_config }}", "/etc/shared/mise.toml")
    |> String.replace(
      "{{ lagrange_egress_env_file | default('/etc/lagrange/egress.env') }}",
      Path.join(dir, "egress.env")
    )
    |> then(&File.write!(helper, &1))

    stub(
      bin,
      "getent",
      "#!/bin/sh\nprintf '%s:x:1000:1000::%s:/bin/bash\\n' \"$2\" \"$ACCOUNT_HOME\"\n"
    )

    stub(bin, "mise", "#!/bin/sh\nshift\nshift\nexec \"$@\"\n")
    File.chmod!(helper, 0o755)
    {user, 0} = System.cmd("id", ["-un"])
    %{bin: bin, helper: helper, user: String.trim(user), home: dir}
  end

  defp stub(bin, name, body) do
    File.write!(Path.join(bin, name), body)
    File.chmod!(Path.join(bin, name), 0o755)
  end

  defp aflags(ctx, flags, caller) do
    env = [
      {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
      {"ACCOUNT_HOME", ctx.home},
      {"ERL_AFLAGS", caller}
    ]

    {out, 0} =
      System.cmd(ctx.helper, flags ++ [ctx.user, "sh", "-c", ~S(printf '%s' "$ERL_AFLAGS")],
        env: env,
        stderr_to_stdout: true
      )

    out
  end

  defp login(caller, times) do
    source = String.duplicate(". #{@login}; ", times)

    {out, 0} =
      System.cmd("sh", ["-c", source <> ~S(printf '%s' "$ERL_AFLAGS")],
        env: [{"ERL_AFLAGS", caller}]
      )

    out
  end

  @tag scenario: "deployment/FR-2639/S1"
  test "lagrange-as starts every VM with busy-wait off and keeps an operator's +sbwt", ctx do
    for flags <- [[], ["-n"], ["-e"]] do
      assert aflags(ctx, flags, nil) == @quiet
      assert aflags(ctx, flags, "+S 4:4") == "+S 4:4 " <> @quiet
      assert aflags(ctx, flags, "+sbwt short") == "+sbwt short"
    end
  end

  @tag scenario: "deployment/FR-2639/S2"
  test "a login shell gets the flags once and keeps an operator's +sbwt" do
    assert login(nil, 1) == @quiet
    assert login(nil, 2) == @quiet
    assert login("+S 8:8", 1) == "+S 8:8 " <> @quiet
    assert login("+sbwt short", 1) == "+sbwt short"

    tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/main.yml"))

    copies = for %{"ansible.builtin.copy" => copy} <- tasks, do: copy
    copy = Enum.find(copies, &(&1["src"] == "lagrange-busy-wait.sh"))
    assert copy["dest"] == "/etc/profile.d/lagrange-busy-wait.sh"
  end
end
