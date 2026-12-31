# protects: a PostgreSQL package change never drops a cluster that holds data or that the host names, a major change upgrades the older cluster of the same name instead of creating an empty one beside it, and every running cluster is dumped before any PostgreSQL package moves, and the loop host dumps its cluster daily and proves each dump restores (deployment/FR-371, deployment/FR-372, deployment/FR-373, deployment/FR-374)
defmodule LagrangeHost.PgLiveClusterTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @script Path.join(LagrangeHost.package_roles(), "databases/files/lagrange-pg-dumps")
  @packages Path.join(LagrangeHost.package_roles(), "databases/tasks/packages.yml")

  @bins %{
    "pg_lsclusters" => ~S"""
    #!/bin/sh
    cat "$STUB_CLUSTERS"
    """,
    "pg_dropcluster" => ~S"""
    #!/bin/sh
    echo "pg_dropcluster $*" >> "$STUB_LOG"
    awk -v v="$2" -v n="$3" '!($1 == v && $2 == n)' "$STUB_CLUSTERS" > "$STUB_CLUSTERS.t"
    mv "$STUB_CLUSTERS.t" "$STUB_CLUSTERS"
    """,
    "pg_upgradecluster" => ~S"""
    #!/bin/sh
    echo "pg_upgradecluster $*" >> "$STUB_LOG"
    old=$(awk -v v="$5" -v n="$6" '$1 == v && $2 == n {print $6}' "$STUB_CLUSTERS")
    port=$(awk -v v="$5" -v n="$6" '$1 == v && $2 == n {print $3}' "$STUB_CLUSTERS")
    new="$STUB_DATA/$2/$6"
    mkdir -p "$new/base"
    for d in $(ls "$old/base"); do
      if [ "$d" != "$STUB_LOSE" ]; then mkdir -p "$new/base/$d"; fi
    done
    echo "$2  $6  $port online postgres $new /dev/null" >> "$STUB_CLUSTERS"
    """,
    "pg_ctlcluster" => ~S"""
    #!/bin/sh
    echo "pg_ctlcluster $*" >> "$STUB_LOG"
    """,
    "runuser" => ~S"""
    #!/bin/sh
    user=$2
    while [ "$1" != "--" ]; do shift; done
    shift
    echo "runuser $*" >> "$STUB_LOG"
    echo "as $user: $*" >> "$STUB_LOG"
    exec "$@"
    """,
    "pg_conftool" => ~S"""
    #!/bin/sh
    [ -f "${STUB_SOCKETS:-}" ] || exit 1
    awk -v v="$2" -v n="$3" '$1 == v && $2 == n {print $3; f = 1} END {exit !f}' "$STUB_SOCKETS"
    """,
    "pg_dumpall" => ~S"""
    #!/bin/sh
    echo "-- dump of $* on $PGHOST"
    [ -z "$STUB_DUMP_FAIL" ] || exit 1
    if [ -n "$STUB_LIVE" ] && [ -f "$STUB_LIVE" ]; then
      awk '$1 ~ /-/ {print "\\connect -reuse-previous=on dbname=\047" $1 "\047"; next} {print "\\connect " $1}' "$STUB_LIVE"
      if [ -n "$STUB_DRIFT_DROP" ]; then
        grep -v "^$STUB_DRIFT_DROP " "$STUB_LIVE" > "$STUB_LIVE.t"
        mv "$STUB_LIVE.t" "$STUB_LIVE"
      fi
    fi
    """,
    "dpkg-query" => ~S"""
    #!/bin/sh
    awk -v p="$3" '$1 == p {print $2; found = 1} END {exit !found}' "$STUB_VERSIONS" | tr -d '\n'
    """,
    "df" => ~S"""
    #!/bin/sh
    printf 'Filesystem 1024-blocks Used Available Capacity Mounted\nx 1 1 %s 1%% /\n' "$STUB_FREE_KB"
    """
  }

  @three [1, 4, 5]
  @held [1, 4, 5, 16384]

  @apt "18.7-1.pgdg13+1"
  @vector "0.8.1-2.pgdg13+1"

  # `clusters`: {version, name, port, state, database directories}.
  defp play(dir, tasks, vars, clusters, opts \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    rows =
      for {version, name, port, state, oids} <- clusters do
        data = Path.join(dir, "data/#{version}/#{name}")
        File.write!(Path.join(mkdir(data), "PG_VERSION"), String.duplicate("x", 4096))
        for oid <- oids, do: mkdir(Path.join([data, "base", to_string(oid)]))
        mkdir(Path.join(dir, "etc/#{version}/#{name}"))
        "#{version}  #{name}  #{port} #{state} postgres #{data} /dev/null"
      end

    File.write!(Path.join(dir, "clusters"), Enum.map_join(rows, &(&1 <> "\n")))
    File.write!(Path.join(dir, "log"), "")

    File.write!(
      Path.join(dir, "versions"),
      Enum.map_join(Keyword.get(opts, :installed, []), fn {p, v} -> "#{p} #{v}\n" end)
    )

    from = fn file ->
      %{"ansible.builtin.include_role" => %{"name" => "databases", "tasks_from" => file}}
    end

    base = %{
      "lagrange_pg_version" => "18",
      "lagrange_postgres_version" => "18.7",
      "lagrange_postgres_apt" => @apt,
      "lagrange_pgvector_apt" => @vector,
      "lagrange_total_mb" => 8192,
      "lagrange_pg_etc" => Path.join(dir, "etc"),
      "lagrange_pg_dump_dir" => Path.join(dir, "dumps"),
      "lagrange_pg_dump_bin" => Path.join(dir, "lagrange-pg-dumps")
    }

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: Map.merge(base, vars),
          tasks: Enum.map(tasks, from)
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
          {"STUB_VERSIONS", Path.join(dir, "versions")},
          {"STUB_LOSE", to_string(opts[:lose] || "")},
          {"STUB_DUMP_FAIL", if(opts[:dump_fails], do: "1", else: "")},
          {"STUB_FREE_KB", "100000000"},
          {"PATH", bin <> ":" <> System.get_env("PATH")}
        ]
      )

    {out, status, File.read!(Path.join(dir, "log"))}
  end

  defp mkdir(path) do
    File.mkdir_p!(path)
    path
  end

  defp dropping(dir, before?, names, clusters) do
    File.write!(Path.join(mkdir(Path.join(dir, "etc/18/main")), "postgresql.conf"), "")

    play(
      dir,
      ["package_cluster.yml"],
      %{
        "lagrange_pg_installed" => %{"changed" => true},
        "lagrange_pg_main_before" => %{"stat" => %{"exists" => before?}},
        "lagrange_db_clusters" => Enum.map(names, &%{"name" => &1, "port" => 5432})
      },
      clusters
    )
  end

  describe "deployment/FR-371/S1" do
    @describetag scenario: "deployment/FR-371/S1"

    test "a minor package change keeps the named cluster main that holds the host's databases",
         %{tmp_dir: dir} do
      {out, 0, log} = dropping(dir, true, ["main"], [{"18", "main", 5432, "online", @held}])

      refute log =~ "pg_dropcluster", out
    end

    test "a default cluster that was there before the install is kept even when no cluster is named main and it holds nothing",
         %{tmp_dir: dir} do
      {out, 0, log} = dropping(dir, true, ["platform"], [{"18", "main", 5433, "online", @three}])

      refute log =~ "pg_dropcluster", out
      assert out =~ "notice: 18/main is kept", out
    end

    test "the install task reads whether main was there before it runs", %{tmp_dir: _} do
      names = Enum.map(YamlElixir.read_from_file!(@packages), & &1["name"])
      tasks = YamlElixir.read_from_file!(@packages)
      at = fn pred -> Enum.find_index(tasks, pred) end

      before = at.(&(&1["register"] == "lagrange_pg_main_before"))
      install = at.(&(&1["register"] == "lagrange_pg_installed"))
      guard = at.(&(get_in(&1, ["ansible.builtin.import_tasks"]) == "package_cluster.yml"))

      assert before && install && guard, inspect(names)
      assert before < install and install < guard, inspect(names)
    end
  end

  describe "deployment/FR-371/S2" do
    @describetag scenario: "deployment/FR-371/S2"

    test "the default cluster this install made, holding only the three databases and named by no row, is dropped",
         %{tmp_dir: dir} do
      {out, 0, log} =
        dropping(dir, false, ["platform"], [{"18", "main", 5433, "online", @three}])

      assert log == "pg_dropcluster --stop 18 main\n", out
    end
  end

  describe "deployment/FR-371/S3" do
    @describetag scenario: "deployment/FR-371/S3"

    test "a default cluster this install made is kept when a named cluster is called main",
         %{tmp_dir: dir} do
      {out, 0, log} = dropping(dir, false, ["main"], [{"18", "main", 5433, "online", @three}])

      refute log =~ "pg_dropcluster", out
    end
  end

  describe "deployment/FR-371/S4" do
    @describetag scenario: "deployment/FR-371/S4"

    test "a default cluster this install made that holds a database fails the play and is not dropped",
         %{tmp_dir: dir} do
      {out, status, log} =
        dropping(dir, false, ["platform"], [{"18", "main", 5433, "online", @held}])

      assert status != 0
      assert out =~ "18/main was made by this package install", out
      assert out =~ "not dropped", out
      refute log =~ "pg_dropcluster", out
    end

    test "a default cluster whose databases cannot be read fails the play and is not dropped",
         %{tmp_dir: dir} do
      {out, status, log} = dropping(dir, false, ["platform"], [])

      assert status != 0
      assert out =~ "not dropped", out
      refute log =~ "pg_dropcluster", out
    end
  end

  defp upgrading(dir, clusters, opts \\ []) do
    play(
      dir,
      ["cluster_upgrade.yml"],
      %{"lagrange_dbc" => %{"name" => "platform", "port" => 5432}},
      clusters,
      opts
    )
  end

  describe "deployment/FR-372/S1" do
    @describetag scenario: "deployment/FR-372/S1"

    test "an older major of the same name that holds databases is upgraded, read back, and kept on manual",
         %{tmp_dir: dir} do
      {out, 0, log} = upgrading(dir, [{"17", "platform", 5432, "online", @held}])

      assert log == "pg_upgradecluster -v 18 -m upgrade 17 platform\n", out
      assert File.read!(Path.join(dir, "etc/17/platform/start.conf")) == "manual\n"
      assert File.dir?(Path.join(dir, "data/18/platform/base/16384"))
    end

    test "the serving cluster converges to auto after an upgrade and when it was already there on manual",
         %{tmp_dir: dir} do
      new = mkdir(Path.join(dir, "etc/18/platform"))
      File.write!(Path.join(new, "postgresql.conf"), "")

      for clusters <- [
            [{"17", "platform", 5432, "online", @held}],
            [{"17", "platform", 5433, "down", @three}, {"18", "platform", 5432, "online", @held}]
          ] do
        File.write!(Path.join(new, "start.conf"), "manual\n")

        {out, 0, _} =
          play(
            dir,
            ["cluster.yml"],
            %{"lagrange_dbc" => %{"name" => "platform", "port" => 5432, "sized" => false}},
            clusters
          )

        assert File.read!(Path.join(new, "start.conf")) == "auto\n", out
        assert File.read!(Path.join(dir, "etc/17/platform/start.conf")) == "manual\n", out
      end
    end

    test "an older major that holds only the three databases is not upgraded", %{tmp_dir: dir} do
      {out, 0, log} = upgrading(dir, [{"17", "platform", 5432, "online", @three}])

      assert log == "", out
    end
  end

  describe "deployment/FR-372/S2" do
    @describetag scenario: "deployment/FR-372/S2"

    test "an empty cluster of the pinned major beside the older one is replaced by the upgrade",
         %{tmp_dir: dir} do
      {out, 0, log} =
        upgrading(dir, [
          {"17", "platform", 5432, "down", @held},
          {"18", "platform", 5433, "online", @three}
        ])

      assert log ==
               "pg_dropcluster --stop 18 platform\npg_upgradecluster -v 18 -m upgrade 17 platform\n",
             out
    end
  end

  describe "deployment/FR-372/S3" do
    @describetag scenario: "deployment/FR-372/S3"

    test "when both majors hold databases nothing is upgraded or dropped", %{tmp_dir: dir} do
      {out, 0, log} =
        upgrading(dir, [
          {"17", "platform", 5433, "down", @held},
          {"18", "platform", 5432, "online", @held}
        ])

      assert log == "", out
    end

    test "on the loop port, a pinned-major cluster of the name that holds databases is not upgraded over",
         %{tmp_dir: dir} do
      {out, status, log} =
        play(
          dir,
          ["loop_find.yml", "loop_upgrade.yml"],
          %{"lagrange_loop_db_port" => 5432},
          [{"17", "main", 5432, "online", @held}, {"18", "main", 5433, "online", @held}]
        )

      assert status != 0
      assert out =~ "18/main already holds databases", out
      assert log == "", out
    end
  end

  describe "deployment/FR-372/S4" do
    @describetag scenario: "deployment/FR-372/S4"

    test "an upgrade that leaves a database behind fails the play naming it", %{tmp_dir: dir} do
      {out, status, _} =
        upgrading(dir, [{"17", "platform", 5432, "online", @held}], lose: 16384)

      assert status != 0
      assert out =~ "lacks", out
      assert out =~ "16384", out
      assert out =~ "pg_ctlcluster 17 platform start", out
    end
  end

  defp dumping(dir, clusters, installed, opts \\ []) do
    play(dir, ["package_dump.yml"], %{}, clusters, Keyword.put(opts, :installed, installed))
  end

  @current [
    {"postgresql-18", @apt},
    {"postgresql-client-18", @apt},
    {"postgresql-18-pgvector", @vector}
  ]
  @older [
    {"postgresql-18", "18.6-1.pgdg13+1"},
    {"postgresql-client-18", "18.6-1.pgdg13+1"},
    {"postgresql-18-pgvector", @vector}
  ]

  defp dumps(dir) do
    case File.ls(Path.join(dir, "dumps/pre-change")) do
      {:ok, files} -> Enum.sort(files)
      _ -> []
    end
  end

  describe "deployment/FR-373/S1" do
    @describetag scenario: "deployment/FR-373/S1"

    test "a package change dumps each running cluster into a root-only directory, and names the one that is down",
         %{tmp_dir: dir} do
      {out, 0, log} =
        dumping(
          dir,
          [
            {"18", "main", 5432, "online", @held},
            {"18", "staging", 5434, "online", @held},
            {"17", "main", 5433, "down", @held}
          ],
          @older
        )

      assert log =~ "runuser pg_dumpall -p 5432", out
      assert log =~ "runuser pg_dumpall -p 5434", out
      refute log =~ "-p 5433", out
      assert [main, staging] = dumps(dir)
      assert main =~ ~r/^\d{8}T\d{6}Z-18-main\.sql\.gz$/
      assert staging =~ ~r/^\d{8}T\d{6}Z-18-staging\.sql\.gz$/

      assert :zlib.gunzip(File.read!(Path.join([dir, "dumps/pre-change", main]))) =~
               "-- dump of -p 5432"

      assert File.stat!(Path.join(dir, "dumps")).mode |> Bitwise.band(0o777) == 0o700

      assert File.stat!(Path.join([dir, "dumps/pre-change", main])).mode |> Bitwise.band(0o777) ==
               0o600

      assert out =~ "17/main", out
    end

    test "a cluster is dumped as its owner through its own socket directory", %{tmp_dir: dir} do
      bin = mkdir(Path.join(dir, "bin"))

      for {name, body} <- @bins do
        File.write!(Path.join(bin, name), body)
        File.chmod!(Path.join(bin, name), 0o755)
      end

      File.write!(
        Path.join(dir, "clusters"),
        "18  platform  5432 online postgres #{dir}/data/platform /dev/null\n" <>
          "18  ci  5435 online loop-ci #{dir}/data/ci /dev/null\n"
      )

      File.write!(Path.join(dir, "sockets"), "18 ci '/var/lib/loop-ci/pg-socket'\n")
      File.write!(Path.join(dir, "log"), "")

      {out, 0} =
        System.cmd("bash", [@script, Path.join(dir, "dumps"), "pre-change", "3"],
          stderr_to_stdout: true,
          env: [
            {"STUB_CLUSTERS", Path.join(dir, "clusters")},
            {"STUB_SOCKETS", Path.join(dir, "sockets")},
            {"STUB_LOG", Path.join(dir, "log")},
            {"STUB_DUMP_FAIL", ""},
            {"PATH", bin <> ":" <> System.get_env("PATH")}
          ]
        )

      log = File.read!(Path.join(dir, "log"))
      assert log =~ "as postgres: pg_dumpall -p 5432", out
      assert log =~ "as loop-ci: pg_dumpall -p 5435", out

      read = fn name ->
        file = Enum.find(dumps(dir), &String.ends_with?(&1, "-18-#{name}.sql.gz"))
        :zlib.gunzip(File.read!(Path.join([dir, "dumps/pre-change", file])))
      end

      assert read.("ci") =~ "on /var/lib/loop-ci/pg-socket"
      assert read.("platform") =~ "on /var/run/postgresql"
    end

    test "a package that is not installed yet counts as a change", %{tmp_dir: dir} do
      {out, 0, _} = dumping(dir, [{"17", "main", 5432, "online", @held}], [])

      assert [_] = dumps(dir), out
    end

    test "the dump runs before the install task", %{tmp_dir: _} do
      tasks = YamlElixir.read_from_file!(@packages)
      dump = Enum.find_index(tasks, &(&1["ansible.builtin.import_tasks"] == "package_dump.yml"))
      install = Enum.find_index(tasks, &(&1["register"] == "lagrange_pg_installed"))

      assert dump && install && dump < install
    end
  end

  describe "deployment/FR-373/S2" do
    @describetag scenario: "deployment/FR-373/S2"

    test "no package change, no dump", %{tmp_dir: dir} do
      {out, 0, log} = dumping(dir, [{"18", "main", 5432, "online", @held}], @current)

      assert dumps(dir) == [], out
      assert log == "", out
    end
  end

  describe "deployment/FR-2228/S3" do
    @describetag scenario: "deployment/FR-2228/S3"

    test "a package change dumps the platform cluster and skips the tenant cluster", %{
      tmp_dir: dir
    } do
      clusters = [
        %{"name" => "platform", "port" => 5432, "role" => "platform"},
        %{"name" => "tenants", "port" => 5433, "role" => "tenant"}
      ]

      {out, 0, log} =
        play(
          dir,
          ["package_dump.yml"],
          %{"lagrange_db_clusters" => clusters},
          [{"18", "platform", 5432, "online", @held}, {"18", "tenants", 5433, "online", @held}],
          installed: @older
        )

      assert [platform] = dumps(dir), out
      assert platform =~ "-18-platform.sql.gz"
      assert log =~ "pg_dumpall -p 5432", out
      refute log =~ "-p 5433", out
      assert out =~ "18/tenants", out
    end
  end

  describe "deployment/FR-373/S3" do
    @describetag scenario: "deployment/FR-373/S3"

    test "the newest three dumps of a cluster are kept", %{tmp_dir: dir} do
      old = ~w(20260101T000000Z 20260201T000000Z 20260301T000000Z)
      mkdir(Path.join(dir, "dumps/pre-change"))
      for s <- old, do: File.write!(Path.join(dir, "dumps/pre-change/#{s}-18-main.sql.gz"), "")
      File.write!(Path.join(dir, "dumps/pre-change/20260101T000000Z-18-staging.sql.gz"), "")

      {out, 0, _} = dumping(dir, [{"18", "main", 5432, "online", @held}], @older)

      assert [
               "20260101T000000Z-18-staging.sql.gz",
               "20260201T000000Z-18-main.sql.gz",
               "20260301T000000Z-18-main.sql.gz",
               newest
             ] = dumps(dir),
             out

      assert newest =~ ~r/^2026\d{4}T\d{6}Z-18-main\.sql\.gz$/
      refute newest =~ ~r/^202601/
    end
  end

  describe "deployment/FR-373/S4" do
    @describetag scenario: "deployment/FR-373/S4"

    test "a dump that fails stops the play and leaves no partial file", %{tmp_dir: dir} do
      {out, status, _} =
        dumping(dir, [{"18", "main", 5432, "online", @held}], @older, dump_fails: true)

      assert status != 0, out
      assert dumps(dir) == [], out
    end
  end

  @role Path.join(LagrangeHost.package_roles(), "databases")

  @check_bins %{
    "psql" => ~S"""
    #!/bin/sh
    src="$STUB_LIVE"; db=postgres; q=""
    while [ $# -gt 0 ]; do
      case "$1" in
        -h) src="$STUB_RESTORED"; shift ;;
        -d) db=$2; shift ;;
        -c) q=$2; shift ;;
      esac
      shift
    done
    if [ -z "$q" ]; then cat > /dev/null; exit 0; fi
    case "$q" in
      *pg_database*) cut -d' ' -f1 "$src" ;;
      *) awk -v d="$db" '$1 == d {print $2}' "$src" ;;
    esac
    """,
    "initdb" => ~S"""
    #!/bin/sh
    mkdir -p "$2"
    """,
    "pg_ctl" => ~S"""
    #!/bin/sh
    echo "pg_ctl $*" >> "$STUB_LOG"
    """,
    "chown" => ~S"""
    #!/bin/sh
    exit 0
    """
  }

  # Runs the dump script itself, as the daily unit does, against stub servers.
  defp daily(dir, live, restored, drift_drop \\ "") do
    bin = mkdir(Path.join(dir, "bin"))

    for {name, body} <- Map.merge(@bins, @check_bins) do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    data = Path.join(dir, "data/18/main")
    mkdir(Path.join(data, "base"))

    File.write!(
      Path.join(dir, "clusters"),
      "18  main  5432 online postgres #{data} /dev/null\n"
    )

    File.write!(Path.join(dir, "log"), "")
    File.write!(Path.join(dir, "live"), live)
    File.write!(Path.join(dir, "restored"), restored)
    mkdir(Path.join(dir, "tmp"))

    System.cmd("bash", [@script, Path.join(dir, "dumps"), "daily", "7", "--check"],
      stderr_to_stdout: true,
      env: [
        {"STUB_CLUSTERS", Path.join(dir, "clusters")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_LIVE", Path.join(dir, "live")},
        {"STUB_RESTORED", Path.join(dir, "restored")},
        {"STUB_DUMP_FAIL", ""},
        {"STUB_DRIFT_DROP", drift_drop},
        {"LAGRANGE_PG_BIN", bin},
        {"TMPDIR", Path.join(dir, "tmp")},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  @databases "postgres 0\nlagrange_loop_dev1 3\nstaging 12\ntemplate1 0\n"

  describe "deployment/FR-374/S1" do
    @describetag scenario: "deployment/FR-374/S1"

    test "the daily run dumps the loop cluster, restores the dump into scratch and finds every database",
         %{tmp_dir: dir} do
      daily_dir = mkdir(Path.join(dir, "dumps/daily"))
      old = for d <- 1..7, do: "2026010#{d}T021500Z-18-main.sql.gz"
      for f <- old, do: File.write!(Path.join(daily_dir, f), "")

      {out, 0} = daily(dir, @databases, @databases)

      assert out =~ "restore check passed for 18/main: 4 databases", out
      files = Enum.sort(File.ls!(daily_dir))
      assert length(files) == 7, inspect(files)
      refute "20260101T021500Z-18-main.sql.gz" in files
      assert File.ls!(Path.join(dir, "tmp")) == []
    end
  end

  describe "deployment/FR-374/S2" do
    @describetag scenario: "deployment/FR-374/S2"

    test "a dump that restores without a database, or with fewer tables, fails naming it and is kept",
         %{tmp_dir: dir} do
      restored = "postgres 0\nlagrange_loop_dev1 2\ntemplate1 0\n"
      {out, status} = daily(dir, @databases, restored)

      assert status != 0, out
      assert out =~ "restore check failed for 18/main", out
      assert out =~ "staging 12", out
      assert out =~ "lagrange_loop_dev1 3", out
      assert [_] = File.ls!(Path.join(dir, "dumps/daily"))
      assert File.ls!(Path.join(dir, "tmp")) == []
    end
  end

  describe "deployment/FR-598/S1" do
    @describetag scenario: "deployment/FR-598/S1"

    test "a database dropped while the dump runs does not fail the check", %{tmp_dir: dir} do
      live = @databases <> "lane_tmp 9\nodd-db 4\n"
      restored = live

      {out, 0} = daily(dir, live, restored, "lane_tmp")

      assert out =~ "restore check passed for 18/main: 5 databases", out
      assert File.ls!(Path.join(dir, "tmp")) == []
    end
  end

  describe "deployment/FR-598/S2" do
    @describetag scenario: "deployment/FR-598/S2"

    test "a table lost in the restore fails naming the database, beside a dropped one",
         %{tmp_dir: dir} do
      live = @databases <> "lane_tmp 9\n"
      restored = "postgres 0\nlagrange_loop_dev1 2\nlane_tmp 9\nstaging 12\ntemplate1 0\n"

      {out, status} = daily(dir, live, restored, "lane_tmp")

      assert status != 0, out
      assert out =~ "restore check failed for 18/main", out
      assert out =~ "lagrange_loop_dev1 3", out
      assert out =~ "for [lagrange_loop_dev1 3] than", out
      assert [_] = File.ls!(Path.join(dir, "dumps/daily"))
    end
  end

  describe "deployment/FR-374/S3" do
    @describetag scenario: "deployment/FR-374/S3"

    test "the loop host runs the checked daily dump from a persistent timer, keeping seven",
         %{tmp_dir: dir} do
      main = YamlElixir.read_from_file!(Path.join(@role, "tasks/main.yml"))
      block = hd(main)["block"]
      dumps = Enum.find(block, &(&1["ansible.builtin.import_tasks"] == "loop_dumps.yml"))
      assert dumps && dumps["when"] =~ "lagrange_db_loop"

      defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))
      assert defaults["lagrange_pg_dump_daily_keep"] == 7

      render = fn template ->
        %{
          "ansible.builtin.template" => %{
            "src" => Path.join(@role, "templates/#{template}.j2"),
            "dest" => Path.join(dir, template)
          }
        }
      end

      File.write!(
        Path.join(dir, "play.yml"),
        JSON.encode!([
          %{
            hosts: "localhost",
            gather_facts: false,
            vars:
              Map.take(
                defaults,
                ~w(lagrange_pg_dump_bin lagrange_pg_dump_dir lagrange_pg_dump_daily_keep lagrange_pg_dump_daily_schedule)
              ),
            tasks: [render.("lagrange-pg-dumps.service"), render.("lagrange-pg-dumps.timer")]
          }
        ])
      )

      [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      {out, 0} =
        LagrangeHost.LocalPlay.cmd(
          ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
          cd: dir,
          stderr_to_stdout: true,
          env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
        )

      service = File.read!(Path.join(dir, "lagrange-pg-dumps.service"))
      timer = File.read!(Path.join(dir, "lagrange-pg-dumps.timer"))

      assert service =~
               "ExecStart=/usr/local/sbin/lagrange-pg-dumps /var/backups/lagrange/postgresql daily 7 --check",
             out

      assert timer =~ ~r/^OnCalendar=\*-\*-\* \d\d:\d\d:00 UTC$/m
      assert timer =~ "Persistent=true"
      assert timer =~ "WantedBy=timers.target"

      tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/loop_dumps.yml"))

      assert Enum.any?(tasks, fn t ->
               get_in(t, ["ansible.builtin.systemd_service", "name"]) == "lagrange-pg-dumps.timer" and
                 t["ansible.builtin.systemd_service"]["enabled"] == true
             end)
    end
  end
end
