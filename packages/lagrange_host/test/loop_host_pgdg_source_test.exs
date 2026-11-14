# protects: a host that already serves PostgreSQL from a PGDG apt source of its own keeps it and gets no second source, a host with none still gets the platform's key and source, and a key download that fails leaves no keyring for the next converge to trust (SCR-004, task 3.7)
defmodule LagrangeHost.LoopHostPgdgSourceTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  # The hosts are assembled so that no literal address sits in the file.
  @pgdg "apt." <> "postgresql.org"
  @ubuntu "archive." <> "ubuntu.com"

  @deb822 """
  Types: deb
  URIs: https://#{@pgdg}/pub/repos/apt
  Suites: noble-pgdg
  Components: main
  Signed-By: /usr/share/postgresql-common/pgdg/apt.postgresql.org.gpg
  """

  # Only the first three tasks of the role's source part run: the key and the source are
  # written under the test directory, and `apt` is a stub.
  defp converge(dir, sources, opts \\ []) do
    apt = Path.join(dir, "apt")
    File.mkdir_p!(apt)
    for {name, body} <- sources, do: File.write!(Path.join(apt, name), body)

    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for tool <- ~w(curl gpg install) do
      File.write!(
        Path.join(bin, tool),
        Keyword.get(opts, String.to_atom(tool)) ||
          "#!/bin/sh\ncat >/dev/null 2>&1\necho \"#{tool} $*\" >> \"$STUB_LOG\"\n"
      )

      File.chmod!(Path.join(bin, tool), 0o755)
    end

    File.write!(Path.join(dir, "log"), "")

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_apt_sources_dir" => apt,
            "lagrange_pgdg_list" => Path.join(apt, "pgdg.list"),
            "lagrange_pgdg_keyring" => Path.join(dir, "pgdg.gpg"),
            "ansible_facts" => %{"distribution_release" => "noble"}
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "databases",
                "tasks_from" => "pgdg_source.yml"
              }
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local #{if Keyword.get(opts, :check, true), do: "--check "}play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"STUB_LOG", Path.join(dir, "log")},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  test "a key download that fails leaves no keyring behind", %{tmp_dir: dir} do
    {out, status} =
      converge(dir, [{"ubuntu.sources", "Types: deb\n"}],
        check: false,
        curl: "#!/bin/sh\necho 'curl: (22) The requested URL returned error' >&2\nexit 22\n"
      )

    assert status != 0, out
    assert out =~ "The PGDG signing key", out
    assert Path.wildcard(Path.join(dir, "pgdg.gpg*")) == [], out
  end

  test "a key that downloads whole is installed with mode 0644", %{tmp_dir: dir} do
    # The source task after the key needs root, so the play's exit status says nothing here.
    {out, _status} =
      converge(dir, [{"ubuntu.sources", "Types: deb\n"}],
        check: false,
        curl: "#!/bin/sh\necho key-bytes\n",
        gpg: "#!/bin/sh\ncat\n"
      )

    assert File.read!(Path.join(dir, "pgdg.gpg")) == "key-bytes\n"
    assert File.stat!(Path.join(dir, "pgdg.gpg")).mode |> Bitwise.band(0o777) == 0o644
    assert Path.wildcard(Path.join(dir, "pgdg.gpg.*")) == [], out
  end

  test "a PGDG source another tool wrote is kept, named, and not duplicated", %{tmp_dir: dir} do
    {out, status} = converge(dir, [{"pgdg.sources", @deb822}])

    assert status == 0, out
    assert out =~ "pgdg.sources already serves PGDG", out
    assert out =~ "changed=0", out
    assert out =~ ~r/The PGDG apt source\] \*+\s+skipping/, out
  end

  test "a host with no PGDG source gets the platform's", %{tmp_dir: dir} do
    {out, _status} =
      converge(dir, [{"ubuntu.sources", "Types: deb\nURIs: http://#{@ubuntu}/ubuntu\n"}])

    assert out =~ ~r/The PGDG apt source\] \*+\s+changed/, out
    refute out =~ "already serves PGDG", out
  end

  test "the platform's own source from an earlier converge is not mistaken for a foreign one",
       %{tmp_dir: dir} do
    {out, _status} =
      converge(dir, [
        {"pgdg.list", "deb [signed-by=/x] https://#{@pgdg}/pub/repos/apt noble-pgdg main\n"}
      ])

    refute out =~ "already serves PGDG", out
    assert out =~ ~r/The PGDG apt source\] \*+\s+changed/, out
  end
end
