defmodule LagrangeHost.LagrangeAsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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
    |> String.replace(
      "{{ lagrange_egress_env_file | default('/etc/lagrange/egress.env') }}",
      Path.join(dir, "egress.env")
    )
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

    test "a tool the checkout pins beyond the host toolchain is never installed", ctx do
      {out, 0} = run(ctx, ["env"])

      assert out =~ "MISE_AUTO_INSTALL=false\n"
      assert out =~ "MISE_EXEC_AUTO_INSTALL=false\n"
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

    @tag scenario: "coding-loop/FR-475/S4"
    test "a script run with sh -c and arguments reaches the account with them and returns its status",
         ctx do
      {out, 3} = run(ctx, ["sh", "-c", ~S{echo "$1 $2"; exit 3}, "sh", "aaaa1111", "5"], ["-n"])

      assert out == "aaaa1111 5\n"
    end

    test "both branches set LANG=C.UTF-8 and drop LC_ALL", ctx do
      path = ctx.bin <> ":" <> System.get_env("PATH")
      {user, 0} = System.cmd("id", ["-un"])

      for flags <- [[], ["-n"]] do
        {out, 0} =
          System.cmd(ctx.helper, flags ++ [String.trim(user), "env"],
            env: [{"PATH", path}, {"ACCOUNT_HOME", ctx.home}, {"LC_ALL", "C"}],
            stderr_to_stdout: true
          )

        lines = String.split(out, "\n", trim: true)
        assert "LANG=C.UTF-8" in lines
        refute Enum.any?(lines, &String.starts_with?(&1, "LC_ALL="))
      end
    end

    test "the account's ~/.local/bin leads PATH once, with and without mise", ctx do
      local = ctx.home <> "/.local/bin"

      for flags <- [[], ["-n"]] do
        {out, 0} = run(ctx, ["sh", "-c", "echo \"$PATH\""], flags)
        path = String.trim(out)
        assert String.starts_with?(path, local <> ":"), path
        assert length(String.split(path, local)) == 2, path
      end

      path = local <> ":" <> ctx.bin <> ":" <> System.get_env("PATH")
      {user, 0} = System.cmd("id", ["-un"])

      {out, 0} =
        System.cmd(ctx.helper, [String.trim(user), "sh", "-c", "echo \"$PATH\""],
          env: [{"PATH", path}, {"ACCOUNT_HOME", ctx.home}],
          stderr_to_stdout: true
        )

      assert length(String.split(out, local)) == 2, out
    end

    test "the account's mix in ~/.local/bin wins over the one in a mise tool dir", ctx do
      local = ctx.home <> "/.local/bin"
      tool = Path.join(ctx.tmp_dir, "mise-tool")

      for dir <- [local, tool] do
        File.mkdir_p!(dir)
        script(dir, "mix", "#!/bin/sh\n")
      end

      script(ctx.bin, "mise", "#!/bin/sh\nshift 2\nPATH=\"#{tool}:$PATH\" exec \"$@\"\n")

      assert run(ctx, ["sh", "-c", "command -v mix"]) == {local <> "/mix\n", 0}
    end

    test "-s runs the toolchain mix, never the one in ~/.local/bin", ctx do
      local = ctx.home <> "/.local/bin"
      tool = Path.join(ctx.tmp_dir, "mise-tool")

      for dir <- [local, tool] do
        File.mkdir_p!(dir)
        script(dir, "mix", "#!/bin/sh\n")
      end

      script(ctx.bin, "mise", "#!/bin/sh\nshift 2\nPATH=\"#{tool}:$PATH\" exec \"$@\"\n")
      path = ctx.bin <> ":" <> System.get_env("PATH")

      assert System.cmd(ctx.helper, ["-s", "sh", "-c", "command -v mix"],
               env: [{"PATH", path}, {"HOME", ctx.home}],
               stderr_to_stdout: true
             ) == {tool <> "/mix\n", 0}
    end

    test "-n runs the command without mise", ctx do
      script(ctx.bin, "mise", "#!/bin/sh\necho mise ran >&2\nexit 9\n")

      {out, 0} = run(ctx, ["echo", "plain"], ["-n"])

      assert out == "plain\n"
    end

    test "a caller other than root reaches another account only through its sudo grant", ctx do
      {me, 0} = System.cmd("id", ["-u"])

      if String.trim(me) != "0" do
        script(ctx.bin, "sudo", """
        #!/bin/sh
        echo "sudo $1 $2 $3" >&2
        echo "sudo: a password is required" >&2
        exit 1
        """)

        {out, status} =
          System.cmd(ctx.helper, ["-n", "acme-ci", "true"],
            env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"ACCOUNT_HOME", ctx.home}],
            stderr_to_stdout: true
          )

        assert status == 1
        assert out =~ "sudo -n -u acme-ci"
        assert out =~ "a password is required"
      end
    end
  end

  describe "a switched account whose working directory is closed to it" do
    setup ctx do
      script(ctx.bin, "id", """
      #!/bin/sh
      [ "$1" = "-u" ] && { echo 0; exit 0; }
      exec /usr/bin/id "$@"
      """)

      script(ctx.bin, "setpriv", """
      #!/bin/sh
      while [ "${1#--}" != "$1" ]; do
        case "$1" in --reuid|--regid) shift ;; esac
        shift
      done
      [ "$1" = test ] && [ -n "$DENY_CWD" ] && exit 1
      exec "$@"
      """)

      :ok
    end

    defp pwd(ctx, deny) do
      cwd = Path.join(ctx.home, "..") |> Path.expand()
      path = ctx.bin <> ":" <> System.get_env("PATH")

      {out, 0} =
        System.cmd(ctx.helper, ["-n", "other", "pwd"],
          cd: cwd,
          env: [{"PATH", path}, {"ACCOUNT_HOME", ctx.home}, {"DENY_CWD", deny}],
          stderr_to_stdout: true
        )

      {String.trim(out), cwd}
    end

    test "starts in the account's HOME", ctx do
      {out, _} = pwd(ctx, "1")
      assert Path.basename(out) == "account"
      assert File.stat!(out).type == :directory
    end

    test "keeps the caller's directory when the account can enter it", ctx do
      {out, cwd} = pwd(ctx, "")
      assert File.stat!(out).inode == File.stat!(cwd).inode
    end
  end

  describe "deployment/FR-076/S1: an account whose primary group has another name" do
    @describetag scenario: "deployment/FR-076/S1"

    # The dev server's lagrange-steward: uid 1001, primary group resher
    # (gid 1000), and no group named lagrange-steward.
    setup ctx do
      script(ctx.bin, "id", """
      #!/bin/sh
      [ "$1" = "-u" ] && { echo 0; exit 0; }
      exec /usr/bin/id "$@"
      """)

      script(ctx.bin, "getent", """
      #!/bin/sh
      case "$1 $2" in
        "passwd lagrange-steward") printf 'lagrange-steward:x:1001:1000::%s:/bin/bash\\n' "$ACCOUNT_HOME" ;;
        "group 1000"|"group resher") echo 'resher:x:1000:' ;;
        *) exit 2 ;;
      esac
      """)

      script(ctx.bin, "setpriv", """
      #!/bin/sh
      printf '%s\\n' "$*" >> "$SETPRIV_LOG"
      while [ "${1#--}" != "$1" ]; do
        case "$1" in
          --regid)
            getent group "$2" >/dev/null || { echo "setpriv: group $2 not found" >&2; exit 1; }
            shift ;;
          --reuid) shift ;;
        esac
        shift
      done
      exec "$@"
      """)

      log = Path.join(ctx.tmp_dir, "setpriv.log")
      {:ok, log: log}
    end

    test "becomes the account with the gid of its passwd entry", ctx do
      {out, status} =
        System.cmd(ctx.helper, ["-n", "lagrange-steward", "echo", "switched"],
          env: [
            {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
            {"ACCOUNT_HOME", ctx.home},
            {"SETPRIV_LOG", ctx.log}
          ],
          stderr_to_stdout: true
        )

      assert {status, out} == {0, "switched\n"}

      calls = ctx.log |> File.read!() |> String.split("\n", trim: true)
      assert calls != []

      for call <- calls do
        assert call =~ ~r/^--reuid lagrange-steward --regid 1000 --init-groups /, call
      end
    end
  end

  describe "deployment/FR-202/S15" do
    @describetag scenario: "deployment/FR-202/S15"

    @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
    @guest %{"lagrange_product" => "shop", "lagrange_host_owner" => "demo"}
    @owner %{"lagrange_product" => "demo"}

    defp toolchain(dir, tasks_from, vars) do
      vars =
        Map.merge(
          %{
            "lagrange_release_name" => vars["lagrange_product"],
            "lagrange_mise_data" => "/opt/#{vars["lagrange_product"]}/mise",
            "lagrange_mise_config" => "/etc/#{vars["lagrange_product"]}/mise.toml",
            "lagrange_mise_apt" => "2026.1.0"
          },
          vars
        )

      File.write!(
        Path.join(dir, "play.yml"),
        JSON.encode!([
          %{
            hosts: "localhost",
            gather_facts: false,
            vars: vars,
            tasks: [
              %{
                "ansible.builtin.include_role" => %{
                  "name" => "toolchain",
                  "tasks_from" => tasks_from,
                  "public" => true
                }
              },
              %{"ansible.builtin.debug" => %{"msg" => "AS {{ lagrange_toolchain_as }}"}}
            ]
          }
        ])
      )

      [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "localhost,"] ++
          ["-c", "local", "--check", "play.yml"],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
          {"LAGRANGE_PRODUCT", nil}
        ]
      )
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest's helper is its own, and the owner keeps the host-wide one", %{tmp_dir: dir} do
      {out, 0} = toolchain(dir, "as.yml", @guest)
      assert out =~ "AS /usr/local/bin/shop-as"

      {out, 0} = toolchain(dir, "as.yml", @owner)
      assert out =~ "AS /usr/local/bin/lagrange-as"
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest's helper runs under its own mise data", ctx do
      dest = Path.join(ctx.tmp_dir, "shop-as")

      {out, status} =
        System.cmd(
          LagrangeHost.priv() <> "/bin/render.sh",
          [
            @template,
            dest,
            "@" <> Path.join(LagrangeHost.package_roles(), "toolchain/defaults/main.yml"),
            JSON.encode!(
              Map.merge(@guest, %{
                "lagrange_release_name" => "shop",
                "lagrange_mise_data" => "/opt/shop/mise",
                "lagrange_mise_config" => "/etc/shop/mise.toml"
              })
            )
          ],
          env: [{"LAGRANGE_PRODUCT", nil}],
          stderr_to_stdout: true
        )

      assert status == 0, out
      File.chmod!(dest, 0o755)
      {user, 0} = System.cmd("id", ["-un"])

      {out, 0} =
        System.cmd(dest, [String.trim(user), "env"],
          env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"ACCOUNT_HOME", ctx.home}],
          stderr_to_stdout: true
        )

      assert out =~ "MISE_DATA_DIR=/opt/shop/mise\n"
      assert out =~ "MISE_GLOBAL_CONFIG_FILE=/etc/shop/mise.toml\n"
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest with another mise pin installs and holds nothing, and says so", %{
      tmp_dir: dir
    } do
      {out, 0} =
        toolchain(dir, "mise.yml", Map.put(@guest, "lagrange_mise_before", ["2025.6.0", "hold"]))

      assert out =~ "NOTICE: mise 2025.6.0 is installed, held by the host owner demo"
      assert out =~ "this product pins 2026.1.0 and installs nothing"
      assert out =~ ~r/changed=0 +unreachable=0 +failed=0/
      refute out =~ ~r/TASK \[toolchain : Install mise\] \**\n(changed|ok)/
      refute out =~ ~r/TASK \[toolchain : Hold mise at the installed version\] \**\n(changed|ok)/
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest at the installed version prints no notice", %{tmp_dir: dir} do
      {out, 0} =
        toolchain(dir, "mise.yml", Map.put(@guest, "lagrange_mise_before", ["2026.1.0", "hold"]))

      refute out =~ "NOTICE"
    end

    @tag subject: "deployment/FR-202/S15"
    test "a guest on a host with no mise refuses and names the owner", %{tmp_dir: dir} do
      {out, status} = toolchain(dir, "mise.yml", Map.put(@guest, "lagrange_mise_before", []))

      assert status != 0, out
      assert out =~ "mise is not installed on this host; converge the host owner demo first"
    end

    @tag subject: "deployment/FR-202/S15"
    test "a tenant's mise notice and refusal name the host it was given", %{tmp_dir: dir} do
      tenant = %{"lagrange_product" => "shop", "lagrange_host" => "box"}

      {out, 0} =
        toolchain(dir, "mise.yml", Map.put(tenant, "lagrange_mise_before", ["2025.6.0", "hold"]))

      assert out =~ "NOTICE: mise 2025.6.0 is installed, held by the host box"

      {out, status} = toolchain(dir, "mise.yml", Map.put(tenant, "lagrange_mise_before", []))
      assert status != 0, out
      assert out =~ "mise is not installed on this host; converge the host box first"
    end
  end

  describe "deployment/FR-2211/S2" do
    @describetag scenario: "deployment/FR-2211/S2"

    test "the command reaches the egress proxy, with and without mise", ctx do
      File.write!(
        Path.join(Path.dirname(ctx.bin), "egress.env"),
        "HTTPS_PROXY=http://127.0.0.1:7898\nNO_PROXY=localhost\nLD_PRELOAD=/x.so\n"
      )

      for flags <- [[], ["-n"]] do
        {out, 0} = run(ctx, ["env"], flags)
        assert out =~ "\nHTTPS_PROXY=http://127.0.0.1:7898\n", out
        assert out =~ "\nNO_PROXY=localhost\n"
        refute out =~ "LD_PRELOAD"
      end
    end

    test "without the file the command gets no proxy from it", ctx do
      {out, 0} = run(ctx, ["env"])
      refute out =~ "HTTPS_PROXY=http://127.0.0.1:7898"
    end
  end

  describe "coding-loop/FR-10192/S1" do
    @describetag scenario: "coding-loop/FR-10192/S1"

    # 178 on 2026-12-18: a lane account's `git fetch` left FETCH_HEAD 0644 in the
    # watch's .git/worktrees/NAME, and the orchestrator's fetch there failed.
    test "both branches run with umask 002 and git trusting every repository", ctx do
      probe = [
        "sh",
        "-c",
        ~s(umask; echo "$GIT_CONFIG_COUNT $GIT_CONFIG_KEY_0 $GIT_CONFIG_VALUE_0")
      ]

      for flags <- [[], ["-n"]] do
        {out, 0} =
          System.cmd(
            "sh",
            ["-c", "umask 022; exec \"$@\"", "sh", ctx.helper | flags ++ [me() | probe]],
            env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"ACCOUNT_HOME", ctx.home}],
            stderr_to_stdout: true
          )

        assert out =~ ~r/^0*2$/m, inspect({flags, out})
        assert out =~ "1 safe.directory *\n"
      end
    end
  end

  defp me do
    {user, 0} = System.cmd("id", ["-un"])
    String.trim(user)
  end
end
