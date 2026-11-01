defmodule LagrangeHost.LagrangeAsTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @template Path.join(LagrangeHost.package_roles(), "toolchain/templates/lagrange-as.j2")
  @data "/opt/shared/mise"
  @config "/etc/shared/mise.toml"

  setup %{tmp_dir: dir} do
    me = dir |> Path.join("account") |> tap(&File.mkdir_p!/1)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    helper = Path.join(bin, "lagrange-as")

    @template
    |> File.read!()
    |> String.replace("{{ lagrange_mise_data }}", @data)
    |> String.replace("{{ lagrange_mise_config }}", @config)
    |> then(&File.write!(helper, &1))

    File.chmod!(helper, 0o755)

    script(bin, "getent", """
    #!/bin/sh
    printf '%s:x:1000:1000::%s:/bin/bash\\n' "$2" "$ACCOUNT_HOME"
    """)

    script(bin, "mise", """
    #!/bin/sh
    shift
    shift
    exec "$@"
    """)

    {:ok, bin: bin, home: me, helper: helper}
  end

  defp script(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
  end

  defp run(ctx, args, flags \\ []) do
    {user, 0} = System.cmd("id", ["-un"])
    path = ctx.bin <> ":" <> System.get_env("PATH")

    System.cmd(ctx.helper, flags ++ [String.trim(user) | args],
      env: [{"PATH", path}, {"ACCOUNT_HOME", ctx.home}],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-076/S1: the build account runs the toolchain" do
    @describetag scenario: "deployment/FR-076/S1"

    test "mise's state and cache sit under the account's own home", ctx do
      {out, 0} = run(ctx, ["env"])

      env =
        out
        |> String.split("\n", trim: true)
        |> Map.new(&List.to_tuple(String.split(&1, "=", parts: 2)))

      assert env["HOME"] == ctx.home
      assert env["MISE_STATE_DIR"] == ctx.home <> "/.local/state/mise"
      assert env["MISE_CACHE_DIR"] == ctx.home <> "/.cache/mise"
      assert env["MISE_DATA_DIR"] == @data
      assert env["MISE_GLOBAL_CONFIG_FILE"] == @config
    end

    test "-s keeps the caller's HOME", ctx do
      path = ctx.bin <> ":" <> System.get_env("PATH")

      {out, 0} =
        System.cmd(ctx.helper, ["-s", "env"],
          env: [{"PATH", path}, {"HOME", "/inherited/home"}],
          stderr_to_stdout: true
        )

      assert out =~ "HOME=/inherited/home\n"
      assert out =~ "MISE_STATE_DIR=/inherited/home/.local/state/mise\n"
    end

    test "-n runs the command without mise", ctx do
      script(ctx.bin, "mise", "#!/bin/sh\necho mise ran >&2\nexit 9\n")

      {out, 0} = run(ctx, ["echo", "plain"], ["-n"])

      assert out == "plain\n"
    end

    test "another account is refused unless root runs it", ctx do
      {me, 0} = System.cmd("id", ["-u"])

      if String.trim(me) != "0" do
        {out, status} =
          System.cmd(ctx.helper, ["axonn-ci", "true"],
            env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"ACCOUNT_HOME", ctx.home}],
            stderr_to_stdout: true
          )

        assert status == 2
        assert out =~ "run as root to become axonn-ci"
      end
    end
  end
end
