# protects: the loop host grants userns to the loop accounts' Playwright browser binary alone, loads the profile, and reads back that the browser starts sandboxed (deployment/FR-415/S1)
defmodule LagrangeHost.LoopBrowserProfileTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @rel ".cache/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell"

  defp passwd(name, home),
    do: %{item: name, rc: 0, stdout: "#{name}:x:1000:1000::#{home}:/bin/bash"}

  defp stubs(dir, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    aa = Path.join(dir, "apparmor.d")
    File.mkdir_p!(aa)
    kernel = Path.join(dir, "kernel_profiles")
    File.write!(kernel, "")
    File.write!(Path.join(dir, "parser.log"), "")

    # The parser stub loads the profile the way the kernel would: it adds the profile's name to the kernel's list.
    File.write!(Path.join(bin, "apparmor_parser"), parser(dir, kernel, opts[:load] != false))

    File.write!(Path.join(bin, "lagrange-as"), """
    #!/bin/sh
    # lagrange-as -n ACCOUNT COMMAND...
    shift 2
    exec "$@"
    """)

    for f <- ~w(apparmor_parser lagrange-as), do: File.chmod!(Path.join(bin, f), 0o755)
    %{aa: aa, kernel: kernel, as: Path.join(bin, "lagrange-as")}
  end

  defp parser(dir, kernel, load?) do
    add =
      if load?,
        do:
          "name=$(sed -n 's/^profile \\([^ ]*\\) .*/\\1/p' \"$3\"); echo \"$name (unconfined)\" >> \"#{kernel}\"",
        else: ""

    "#!/bin/sh\necho \"$*\" >> \"#{dir}/parser.log\"\n" <> add <> "\n"
  end

  defp browser(home, body) do
    path = Path.join(home, String.replace(@rel, "*", "1248"))
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  defp converge(dir, s, homes, kernel_apply) do
    File.mkdir_p!(Path.join(dir, "templates"))
    File.cp!(Path.join(@role, "tasks/apparmor_browser.yml"), Path.join(dir, "tasks.yml"))

    File.cp!(
      Path.join(@role, "templates/loop-browser.j2"),
      Path.join(dir, "templates/loop-browser.j2")
    )

    results = for {name, home} <- homes, do: passwd(name, home)

    vars = %{
      lagrange_product: "lagrange-loop",
      lagrange_browser_aa_dir: s.aa,
      lagrange_browser_aa_profiles: s.kernel,
      lagrange_loop_as: s.as,
      lagrange_kernel_apply: kernel_apply,
      lagrange_loop_passwd: %{results: results}
    }

    File.write!(Path.join(dir, "vars.json"), JSON.encode!(vars))

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          connection: "local",
          gather_facts: false,
          vars_files: [Path.join(@role, "defaults/main.yml")],
          tasks: [%{"ansible.builtin.import_tasks": "tasks.yml"}]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml -e @vars.json),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  defp attachment(profile) do
    [_, attach] = Regex.run(~r/^profile \S+ (\S+) flags=\(unconfined\) \{$/m, profile)

    # apparmor_parser 4.0.1 refuses an attachment that does not start with `/`
    # ("unexpected TOK_CONDID"), so `{/home/a,/home/b}/...` never loads.
    assert String.starts_with?(attach, "/"), "attachment #{attach} does not start with /"

    case Regex.run(~r/^\/\{(.+)\}(\/.*)$/, attach) do
      [_, homes, rest] -> for h <- String.split(homes, ","), do: "/" <> h <> rest
      nil -> [attach]
    end
  end

  describe "deployment/FR-415/S1" do
    @describetag scenario: "deployment/FR-415/S1"

    test "the profile names each account's browser path and no other, and a second run changes nothing",
         %{tmp_dir: dir} do
      s = stubs(dir)
      {out, 0} = converge(dir, s, [{"dev1", "/home/dev1"}, {"dev2", "/home/dev2"}], false)
      assert changed(out) >= 1

      profile = File.read!(Path.join(s.aa, "lagrange-loop-browser"))

      assert attachment(profile) == ["/home/dev1/#{@rel}", "/home/dev2/#{@rel}"]
      assert length(Regex.scan(~r/^\s*userns,$/m, profile)) == 1
      refute profile =~ "**"
      refute profile =~ "/home/*"
      refute profile =~ "/usr"
      assert profile =~ "include if exists <local/lagrange-loop-browser>"

      {out, 0} = converge(dir, s, [{"dev1", "/home/dev1"}, {"dev2", "/home/dev2"}], false)
      assert changed(out) == 0
    end

    test "one account gets its path without an alternation", %{tmp_dir: dir} do
      s = stubs(dir)
      {_, 0} = converge(dir, s, [{"dev1", "/home/dev1"}], false)
      profile = File.read!(Path.join(s.aa, "lagrange-loop-browser"))
      assert attachment(profile) == ["/home/dev1/#{@rel}"]
      refute profile =~ "{/home"
    end
  end

  describe "deployment/FR-415 load and read-back" do
    @describetag scenario: "deployment/FR-415/S1"

    test "the profile is loaded once and again only when its file changes", %{tmp_dir: dir} do
      s = stubs(dir)
      {_, 0} = converge(dir, s, [{"dev1", "/home/dev1"}], true)
      assert File.read!(Path.join(dir, "parser.log")) =~ "-r -W #{s.aa}/lagrange-loop-browser"
      log = File.read!(Path.join(dir, "parser.log"))

      {out, 0} = converge(dir, s, [{"dev1", "/home/dev1"}], true)
      assert changed(out) == 0
      assert File.read!(Path.join(dir, "parser.log")) == log

      {_, 0} = converge(dir, s, [{"dev1", "/home/dev1"}, {"dev2", "/home/dev2"}], true)
      assert File.read!(Path.join(dir, "parser.log")) != log
    end

    test "a profile the kernel did not take stops the play", %{tmp_dir: dir} do
      s = stubs(dir, load: false)
      {out, code} = converge(dir, s, [{"dev1", "/home/dev1"}], true)
      assert code != 0
      assert out =~ "lagrange-loop-browser AppArmor profile is not loaded"
    end

    test "a browser that cannot create its sandbox stops the play naming the account",
         %{tmp_dir: dir} do
      s = stubs(dir)
      home = Path.join(dir, "home/dev1")
      browser(home, ~s(echo "FATAL: No usable sandbox!" >&2; exit 133\n))

      {out, code} = converge(dir, s, [{"dev1", home}], true)
      assert code != 0
      assert out =~ "dev1"
      assert out =~ "No usable sandbox"
    end

    test "a browser that starts passes, and a missing browser is a named warning",
         %{tmp_dir: dir} do
      s = stubs(dir)
      home = Path.join(dir, "home/dev1")
      browser(home, "echo '<html></html>'\n")

      {_, 0} = converge(dir, s, [{"dev1", home}], true)

      {out, 0} = converge(dir, s, [{"dev2", Path.join(dir, "home/dev2")}], true)
      assert out =~ "dev2"
      assert out =~ "not installed"
    end
  end
end
