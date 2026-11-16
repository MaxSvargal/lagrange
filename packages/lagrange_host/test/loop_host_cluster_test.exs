# protects: the loop cluster is the one on the loop port whatever its name, an older major is upgraded by copy with the old one kept and noticed and never dropped, and a copy that would not fit is refused before anything moves (deployment/FR-249/S1, S2, S4)
defmodule LagrangeHost.LoopHostClusterTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  @bins %{
    "pg_lsclusters" => ~S|#!/bin/sh
cat "$STUB_CLUSTERS"
|,
    "pg_upgradecluster" => ~S"""
    #!/bin/sh
    echo "pg_upgradecluster $@" >> "$STUB_LOG"
    old=$(awk -v v="$5" -v n="$6" '$1 == v && $2 == n {print $6}' "$STUB_CLUSTERS")
    mkdir -p "$STUB_DATA/$2/$6"
    cp -R "$old/base" "$STUB_DATA/$2/$6/base"
    echo "$2  $6  5432 online postgres $STUB_DATA/$2/$6 /dev/null" >> "$STUB_CLUSTERS"
    """,
    "pg_dropcluster" => ~S|#!/bin/sh
echo "pg_dropcluster $@" >> "$STUB_LOG"
|,
    "df" => ~S|#!/bin/sh
printf 'Filesystem 1024-blocks Used Available Capacity Mounted\nx 1 1 %s 1%% /\n' "$STUB_FREE_KB"
|
  }

  @dump ~S"""
  {{ {"clusters": lagrange_db_clusters, "version": lagrange_pg_version, "found": lagrange_loop_found, "state": (lagrange_cluster_state.stdout | default('')) | trim} | to_json }}
  """

  defp play(dir, clusters, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    data = Path.join(dir, "data/17/main")
    File.mkdir_p!(data)
    File.write!(Path.join(data, "PG_VERSION"), String.duplicate("x", 4096))
    File.mkdir_p!(Path.join(dir, "etc/17/main"))
    for oid <- ~w(1 4 5 16384), do: File.mkdir_p!(Path.join([data, "base", oid]))

    rows =
      for {version, name, port, state} <- clusters do
        "#{version}  #{name}  #{port} #{state} postgres #{Path.join(dir, "data/#{version}/#{name}")} /dev/null"
      end

    File.write!(Path.join(dir, "clusters"), Enum.join(rows, "\n") <> "\n")
    File.write!(Path.join(dir, "log"), "")

    from = fn file ->
      %{"ansible.builtin.include_role" => %{"name" => "databases", "tasks_from" => file}}
    end

    dump = %{
      "ansible.builtin.copy" => %{
        "dest" => Path.join(dir, "out.json"),
        "content" => @dump
      }
    }

    upgrade = if Keyword.get(opts, :upgrade, false), do: [from.("loop_upgrade.yml")], else: []
    state = if Keyword.get(opts, :state, false), do: [from.("cluster_state.yml")], else: []
    tasks = [from.("loop_find.yml")] ++ upgrade ++ state ++ [from.("loop_notice.yml"), dump]

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_postgres_version" => "18.6",
            "lagrange_total_mb" => 8192,
            "lagrange_loop_db_port" => 5432,
            "lagrange_dbc" => %{"name" => "main", "port" => 5432},
            "lagrange_pg_etc" => Path.join(dir, "etc")
          },
          tasks: tasks
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
          {"STUB_CLUSTERS", Path.join(dir, "clusters")},
          {"STUB_LOG", Path.join(dir, "log")},
          {"STUB_DATA", Path.join(dir, "data")},
          {"STUB_FREE_KB", to_string(opts[:free_kb] || 100_000_000)},
          {"PATH", bin <> ":" <> System.get_env("PATH")}
        ]
      )

    result =
      case File.read(Path.join(dir, "out.json")) do
        {:ok, json} -> JSON.decode!(json)
        _ -> nil
      end

    {out, status, result, File.read!(Path.join(dir, "log"))}
  end

  describe "deployment/FR-249/S2" do
    @describetag scenario: "deployment/FR-249/S2"

    test "a host with no cluster on the port gets <pinned major>/loop there, sized once", %{
      tmp_dir: dir
    } do
      {out, 0, result, _} = play(dir, [])

      assert [%{"name" => "loop", "port" => "5432", "sized" => true, "role" => "loop"}] =
               result["clusters"]

      assert result["version"] == "18", out
    end
  end

  describe "deployment/FR-249/S1 read-back" do
    @describetag scenario: "deployment/FR-249/S1"

    test "the state read names the pinned major's cluster when the older one is also called main",
         %{tmp_dir: dir} do
      {out, 0, result, _} =
        play(dir, [{"17", "main", 5433, "down"}, {"18", "main", 5432, "online"}], state: true)

      assert result["state"] == "5432 online", out
    end
  end

  describe "deployment/FR-249/S4" do
    @describetag scenario: "deployment/FR-249/S4"

    test "a cluster on the pinned major is adopted by its port with no rename or sizing, and the older one is noticed",
         %{tmp_dir: dir} do
      {out, 0, result, log} =
        play(dir, [{"18", "main", 5432, "online"}, {"17", "main", 5433, "down"}])

      assert [%{"name" => "main", "port" => "5432", "sized" => false}] = result["clusters"]
      assert out =~ "pg_dropcluster 17 main", out
      refute out =~ "pg_dropcluster 18", out
      assert log == ""
    end
  end

  describe "deployment/FR-249/S1" do
    @describetag scenario: "deployment/FR-249/S1"

    test "an older major on the port is upgraded by copy, sized once, kept and noticed, never dropped",
         %{tmp_dir: dir} do
      {out, 0, result, log} = play(dir, [{"17", "main", 5432, "online"}], upgrade: true)

      assert log == "pg_upgradecluster -v 18 -m upgrade 17 main\n"
      assert [%{"name" => "main", "sized" => true}] = result["clusters"]
      assert File.read!(Path.join(dir, "etc/17/main/start.conf")) == "manual\n"
      assert out =~ "pg_dropcluster 17 main", out
    end

    test "a copy that does not fit is refused naming both sizes, and nothing moves", %{
      tmp_dir: dir
    } do
      {out, status, _, log} =
        play(dir, [{"17", "main", 5432, "online"}], upgrade: true, free_kb: 2)

      assert status != 0
      assert out =~ "copies", out
      assert out =~ "free", out
      assert log == ""
    end
  end
end
