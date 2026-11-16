# protects: the databases role installs each PostgreSQL package at its services.env pin, keeps a newer build the host already runs instead of downgrading it under a running cluster, names it in a notice, and reads back the version it installed
defmodule LagrangeHost.DatabasesPackagesTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks Path.join(LagrangeHost.package_roles(), "databases/tasks/packages.yml")
  @pin "18.7-1.pgdg24.04+2"
  @newer "18.10-1.pgdg24.04+1"
  @vector "0.8.1-2.pgdg24.04+1"
  @pins "postgresql-18=#{@pin}\npostgresql-client-18=#{@pin}\npostgresql-18-pgvector=#{@vector}\n"

  @bins %{
    "dpkg-query" => ~S|#!/bin/sh
for p; do :; done
awk -v p="$p" '$1 == p { print $2 " " $3 " " $4 " " $5; found = 1 } END { exit !found }' "$STUB_INSTALLED"
|,
    "dpkg" => ~S"""
    #!/bin/sh
    [ "$1" = --compare-versions ] && [ "$3" = gt ] || exit 2
    [ "$2" != "$4" ] && [ "$(printf '%s\n%s\n' "$2" "$4" | sort -V | tail -n 1)" = "$2" ]
    """
  }

  defp tasks, do: YamlElixir.read_from_file!(@tasks)
  defp task(name), do: Enum.find(tasks(), &(&1["name"] == name))

  # The read step's script run over stub dpkg tools; `{stdout, stderr}`.
  defp read(dir, installed) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.write!(
      Path.join(dir, "installed"),
      Enum.map_join(installed, fn {p, status, v} -> "#{p} #{status} #{v}\n" end)
    )

    %{"ansible.builtin.command" => %{"argv" => ["bash", "-c", script, "bash" | _]}} =
      task("The version each database package is installed at")

    args = [
      "postgresql-18",
      @pin,
      "postgresql-client-18",
      @pin,
      "postgresql-18-pgvector",
      @vector
    ]

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"STUB_INSTALLED", Path.join(dir, "installed")}
    ]

    {out, 0} = System.cmd("bash", ["-c", "{ #{script}\n} 2>/dev/null", "bash" | args], env: env)

    {err, 0} =
      System.cmd("bash", ["-c", "{ #{script}\n} 2>&1 >/dev/null", "bash" | args], env: env)

    {out, err}
  end

  defp installed(version, status \\ "install ok installed"),
    do: [{"postgresql-18", status, version}, {"postgresql-client-18", status, version}]

  test "a host with nothing installed, or an older build, gets every package at its pin",
       %{tmp_dir: dir} do
    assert read(dir, []) == {@pins, ""}
    assert read(dir, installed("18.6-1.pgdg24.04+2")) == {@pins, ""}
    assert read(dir, installed(@pin)) == {@pins, ""}
    assert read(dir, installed(@newer, "deinstall ok config-files")) == {@pins, ""}
  end

  test "a newer build the host runs is kept, never downgraded, and named", %{tmp_dir: dir} do
    assert read(dir, installed(@newer)) ==
             {"postgresql-18=#{@newer}\npostgresql-client-18=#{@newer}\npostgresql-18-pgvector=#{@vector}\n",
              "postgresql-18 is #{@newer}, newer than the pin #{@pin}\n" <>
                "postgresql-client-18 is #{@newer}, newer than the pin #{@pin}\n"}
  end

  test "the apt tasks install what the read step chose, never with a downgrade, and the read-back checks it" do
    refute File.read!(@tasks) =~ ~r/allow[_-]downgrade/

    assert task("PostgreSQL and its client")["ansible.builtin.apt"]["name"] ==
             "{{ lagrange_pg_want[:2] }}"

    assert task("The vector extension package")["ansible.builtin.apt"]["name"] ==
             "{{ lagrange_pg_want[2] }}"

    assert task("Read the installed database package versions")["loop"] ==
             "{{ lagrange_pg_want }}"

    assert %{"ansible.builtin.debug" => %{"msg" => "notice: " <> _}, "loop" => loop} =
             task(
               "A database package newer than its pin is kept, and the converge says to bump the pin"
             )

    assert loop == "{{ lagrange_pg_wanted.stderr_lines }}"
  end
end
