defmodule LagrangeHost.BackupsScenarioRenderTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.priv(), "molecule/backups-scenario.sh")
  @roles Path.join(LagrangeHost.priv(), "ansible/roles")
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @secrets ~w(BACKUP_ACCESS_KEY_ID BACKUP_SECRET_ACCESS_KEY PGBACKREST_CIPHER_PASS RESTIC_PASSWORD RCLONE_CRYPT_PASSWORD RCLONE_CRYPT_SALT)

  defp heredoc(source, opener) do
    [_, rest] = String.split(source, opener <> "\n", parts: 2)
    [body, _] = String.split(rest, "\nPY\n", parts: 2)
    body
  end

  defp localise(code, dir) do
    paths = %{
      "/etc/demo/secrets/" => dir <> "/secrets/",
      "/tmp/" => dir <> "/",
      "/roles/" => @roles <> "/"
    }

    String.replace(code, Map.keys(paths), &paths[&1])
  end

  defp python(file) do
    [core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins), capture: :all_but_first)

    fn args ->
      System.cmd(
        "uv",
        [
          "run",
          "-q",
          "--no-project",
          "--with",
          "ansible-core==#{core}",
          "python",
          "-I",
          file | args
        ],
        stderr_to_stdout: true
      )
    end
  end

  test "the scenario's render.py resolves the real backups defaults and renders every template it uses",
       %{tmp_dir: dir} do
    source = File.read!(@script)
    File.mkdir_p!(Path.join(dir, "secrets"))
    Enum.each(@secrets, &File.write!(Path.join([dir, "secrets", &1]), "secret-#{&1}"))
    File.write!(Path.join(dir, "obscured.PASSWORD"), "obscured")
    File.write!(Path.join(dir, "obscured.PASSWORD2"), "obscured-salt")

    vars = Path.join(dir, "vars.py")
    File.write!(vars, localise(heredoc(source, "python3 - <<'PY'"), dir))
    assert {_, 0} = python(vars).([])

    render = Path.join(dir, "render.py")
    File.write!(render, localise(heredoc(source, "cat >/tmp/render.py <<'PY'"), dir))

    [scripts] = Regex.run(~r/for script in (.*?); do/s, source, capture: :all_but_first)

    script_templates =
      for "demo-" <> s <- String.split(scripts, ~r/[\s\\]+/, trim: true), do: "product-#{s}.j2"

    file_templates =
      for [t] <-
            Regex.scan(~r/^render backups\/templates\/(\S+\.j2) /m, source,
              capture: :all_but_first
            ),
          do: t

    for template <- script_templates ++ file_templates do
      out = Path.join(dir, template)

      {log, status} =
        python(render).([Path.join(@roles, "backups/templates/#{template}"), out, "{}"])

      assert status == 0, "#{template}: #{log}"

      assert File.read!(out) != ""
    end
  end

  @tag subject: "LagrangeHost/scenario-renders-every-installed-script"
  test "the molecule scenario renders every script the role installs under /usr/local/sbin" do
    role = Path.join(@roles, "backups")
    name = ~r/\{\{ lagrange_product \}\}-([a-z-]+)/

    from_tasks =
      for file <- Path.wildcard("#{role}/tasks/*.yml"),
          line <- String.split(File.read!(file), "\n"),
          line =~ ~r/^\s*loop: \[/,
          [_, script] <- Regex.scan(name, line),
          do: script

    from_defaults =
      for line <- String.split(File.read!(Path.join(role, "defaults/main.yml")), "\n"),
          line =~ ~r/^lagrange_backup_scripts:/,
          [_, script] <- Regex.scan(name, line),
          do: script

    installed = Enum.uniq(from_tasks ++ from_defaults)
    assert "restic-unlock" in installed, inspect(installed)

    [scripts] =
      Regex.run(~r/for script in (.*?); do/s, File.read!(@script), capture: :all_but_first)

    rendered = for "demo-" <> s <- String.split(scripts, ~r/[\s\\]+/, trim: true), do: s

    assert installed -- rendered == [],
           "the scenario does not render these installed scripts: #{inspect(installed -- rendered)}"
  end
end
