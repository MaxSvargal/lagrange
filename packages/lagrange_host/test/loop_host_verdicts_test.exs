# protects: every finished run of a loop host gate appends exactly one row to the host's verdict stream,
# written by the run itself as it ends and never by the command that started it, two writers never interleave,
# a retried row is read once, a run an earlier boot left unfinished is written `lost` at boot, and
# `lagrange-verdicts --follow --after ID` resumes with no row missed (deployment/FR-359/S1 to S5)
defmodule LagrangeHost.LoopHostVerdictsTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase, only: [git: 1, git: 2, seed_mirror: 1, write_bins: 2]

  @files Path.join(LagrangeHost.package_roles(), "loop_host/files")
  @writer Path.join(@files, "lagrange-verdict")
  @reader Path.join(@files, "lagrange-verdicts")
  @prepush Path.join(@files, "lagrange-prepush")
  @green Path.join(@files, "lagrange-green")

  @bins %{
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
if [ "$1" = gatehouse.run ]; then shift; fi
case "$1" in
  prepush)
    if [ -n "$STUB_HOLD" ]; then
      i=0
      while [ ! -e "$STUB_HOLD" ] && [ "$i" -lt 600 ]; do sleep 0.05; i=$((i + 1)); done
    fi
    if [ -e "$STUB_PREPUSH_FAIL" ]; then
      printf '  compile   ok        2.0\n  affected  FAILED    3.0  fix: see the test\n  canary    FAILED    1.0  fix: rerun\n'
      exit 1
    fi ;;
  test.tiers)
    if [ -e "$STUB_TIERS_FAIL" ]; then echo "  molecule_loop_host FAILED (1), full log at /tmp/m.log"; exit 1; fi ;;
esac
exit 0
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --unit=*) unit=${1#--unit=} ;;
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
if [ -n "$STUB_DETACH" ]; then
  echo "$unit" >> "$STUB_ACTIVE"
  ( "$@"; grep -vx "$unit" "$STUB_ACTIVE" > "$STUB_ACTIVE.new"; mv "$STUB_ACTIVE.new" "$STUB_ACTIVE" ) > /dev/null 2>&1 &
  exit 0
fi
exec "$@"
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in
  list-units) [ -s "$STUB_ACTIVE" ] && while read -r u; do echo "$u loaded active running prepush"; done < "$STUB_ACTIVE"; exit 0 ;;
  is-active) [ -s "$STUB_ACTIVE" ] && grep -qx "$4" "$STUB_ACTIVE"; exit ;;
esac
exit 0
|
  }

  setup %{tmp_dir: dir} do
    mirror = seed_mirror(dir)
    git(~w(push #{mirror} develop:main), cd: Path.join(dir, "work"))
    clone = Path.join(dir, "prepush/demo")
    git(~w(clone -q --branch develop #{mirror} #{clone}))
    bin = write_bins(dir, @bins)
    logs = Path.join(dir, "logs")
    File.mkdir_p!(logs)

    File.write!(Path.join(dir, "prepush.env"), """
    PREPUSH_REPO=demo
    PREPUSH_CLONE=#{clone}
    PREPUSH_LOGS=#{logs}
    PREPUSH_DOCKER_HOST=unix:///nonexistent
    PREPUSH_AS=#{Path.join(bin, "lagrange-as")}
    PREPUSH_SEATS=2
    PREPUSH_VERDICT=#{@writer}
    """)

    sha = git(~w(rev-parse develop), cd: mirror)

    %{
      dir: dir,
      mirror: mirror,
      logs: logs,
      sha: sha,
      short: String.slice(sha, 0, 8),
      stream: Path.join(dir, "verdicts/stream.jsonl")
    }
  end

  defp env(ctx, extra \\ []) do
    [
      {"HOME", ctx.dir},
      {"LAGRANGE_PREPUSH_CONF", Path.join(ctx.dir, "prepush.env")},
      {"LAGRANGE_PREPUSH_POLL", "0.05"},
      {"LAGRANGE_PREPUSH_LOADAVG", Path.join(ctx.dir, "no-such-loadavg")},
      {"LAGRANGE_VERDICTS", ctx.stream},
      {"LAGRANGE_VERDICT_LOAD", "63.2"},
      {"LAGRANGE_VERDICT_TURNS", "32"},
      {"LAGRANGE_VERDICT_BOOT", "boot1"},
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_SYSTEM", "/dev/null"},
      {"STUB_ACTIVE", Path.join(ctx.dir, "active")},
      {"STUB_PREPUSH_FAIL", Path.join(ctx.dir, "prepush_fails")},
      {"STUB_TIERS_FAIL", Path.join(ctx.dir, "tiers_fail")},
      {"PATH", Path.join(ctx.dir, "bin") <> ":" <> System.get_env("PATH")}
    ] ++ extra
  end

  defp run(ctx, script, args, extra \\ []),
    do: System.cmd(script, args, env: env(ctx, extra), stderr_to_stdout: true)

  defp rows(ctx) do
    {out, 0} = run(ctx, @reader, [])
    out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
  end

  defp verdicts(ctx), do: Enum.filter(rows(ctx), &(&1["row"] == "verdict"))

  defp follow(ctx, args) do
    port =
      Port.open({:spawn_executable, @reader}, [
        :binary,
        :exit_status,
        {:line, 8192},
        args: ["--follow" | args],
        env: for({k, v} <- env(ctx), do: {String.to_charlist(k), String.to_charlist(v)})
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)

    on_exit(fn ->
      System.cmd("kill", ["#{pid}"], stderr_to_stdout: true)
      System.cmd("pkill", ["-P", "#{pid}"])
    end)

    port
  end

  defp next_row(port, timeout \\ 15_000) do
    receive do
      {^port, {:data, {:eol, line}}} -> JSON.decode!(line)
    after
      timeout -> :none
    end
  end

  describe "deployment/FR-359/S1" do
    @describetag scenario: "deployment/FR-359/S1"

    test "a red prepush is one row with its failed steps, written by the run as it ends, not by the start",
         ctx do
      File.touch!(Path.join(ctx.dir, "prepush_fails"))
      hold = Path.join(ctx.dir, "release")
      port = follow(ctx, [])

      {out, 0} =
        run(ctx, @prepush, ["develop", ctx.sha], [{"STUB_DETACH", "1"}, {"STUB_HOLD", hold}])

      assert out =~ "unit lagrange-prepush-#{ctx.short}", out

      # The start returned with 0 while the gate still runs: it recorded no verdict, only that the run began.
      started = next_row(port)
      assert started["row"] == "started", inspect(started)
      assert started["gate"] == "prepush" and started["commit"] == ctx.sha
      assert next_row(port, 300) == :none
      assert verdicts(ctx) == []
      refute File.exists?(Path.join(ctx.logs, "prepush-#{ctx.short}.exit"))

      File.touch!(hold)
      row = next_row(port)

      assert row["row"] == "verdict", inspect(row)
      assert row["id"] == started["run"]
      assert row["repo"] == "demo"
      assert row["status"] == "red"
      assert row["failed"] == ["affected", "canary"]
      assert row["exit"] == 1
      assert row["log"] == Path.join(ctx.logs, "prepush-#{ctx.short}.log")
      assert row["load"] == 63.2 and row["turns"] == 32
      assert row["started_at"] != "" and row["ended_at"] != ""
      assert [^row] = verdicts(ctx)

      # The run writes its exit file before its verdict row, so the row read above means the file is there.
      exit_file = Path.join(ctx.logs, "prepush-#{ctx.short}.exit")
      assert File.read!(exit_file) |> String.trim() == "1"
    end

    test "a green prepush is a green row with exit 0 and no failed step", ctx do
      {_, 0} = run(ctx, @prepush, ["develop", ctx.sha])

      assert [%{"status" => "green", "exit" => 0, "failed" => [], "gate" => "prepush"}] =
               verdicts(ctx)
    end

    test "a cancelled run is one cancelled row, and its unit ending later adds none", ctx do
      hold = Path.join(ctx.dir, "release")
      port = follow(ctx, [])

      {_, 0} =
        run(ctx, @prepush, ["develop", ctx.sha], [{"STUB_DETACH", "1"}, {"STUB_HOLD", hold}])

      # The run writes its `.run` file before its started row, so the cancel finds the run.
      assert %{"row" => "started"} = next_row(port)
      {out, 0} = run(ctx, @prepush, ["--cancel", ctx.short])
      assert out =~ "cancelled", out
      assert %{"row" => "verdict", "status" => "cancelled"} = next_row(port)
      File.touch!(hold)
      assert next_row(port, 1_000) == :none

      assert [%{"status" => "cancelled", "exit" => 130}] = verdicts(ctx)
    end
  end

  describe "deployment/FR-359/S2" do
    @describetag scenario: "deployment/FR-359/S2"

    test "the nightly full tier that fails in a Molecule scenario is a green-full row beside the marker",
         ctx do
      File.touch!(Path.join(ctx.dir, "tiers_fail"))

      {_, 1} = run(ctx, @green, ["--all-tiers", ctx.mirror, @prepush])

      assert File.read!(Path.join(ctx.mirror, "lagrange-green-failed")) =~ ctx.sha
      assert [row] = verdicts(ctx)
      assert row["gate"] == "green-full"
      assert row["status"] == "red"
      assert row["commit"] == ctx.sha
      assert row["failed"] == ["molecule_loop_host"]
    end

    test "a refused proof start is a red green-full row naming the start", ctx do
      File.write!(Path.join(ctx.dir, "bin/refuse"), "#!/bin/sh\necho refused >&2\nexit 2\n")
      File.chmod!(Path.join(ctx.dir, "bin/refuse"), 0o755)

      {_, 1} =
        run(ctx, @green, ["--all-tiers", ctx.mirror, Path.join(ctx.dir, "bin/refuse")], [
          {"LAGRANGE_VERDICT", @writer}
        ])

      assert [%{"gate" => "green-full", "status" => "red", "failed" => ["start"]}] =
               verdicts(ctx)
    end
  end

  describe "deployment/FR-359/S3" do
    @describetag scenario: "deployment/FR-359/S3"

    test "two writers ending in the same second write whole rows, and a retried row is read once",
         ctx do
      # Long rows make an interleaving of two writers visible: each is near the 4 KiB bound.
      # Both runs name one commit, so a reader that keys rows by commit drops one.
      steps = Enum.map_join(1..120, ",", &"step_with_a_long_name_#{&1}")

      writes =
        for n <- 1..20, kind <- [:prepush, :retry, :serve] do
          Task.async(fn ->
            args =
              case kind do
                k when k in [:prepush, :retry] ->
                  ["end", "prepush", "c#{n}", "r#{n}", "1", "failed=#{steps}"]

                :serve ->
                  ["end", "serve", "c#{n}", "rel#{n}", "0", "repo=shop", "failed=#{steps}"]
              end

            {_, 0} = run(ctx, @writer, args)
          end)
        end

      Task.await_many(writes, 30_000)

      raw = ctx.stream |> File.read!() |> String.split("\n", trim: true)
      assert length(raw) == 60
      assert Enum.all?(raw, &match?({:ok, %{"row" => "verdict"}}, JSON.decode(&1)))

      ids = Enum.map(verdicts(ctx), & &1["id"])
      assert length(ids) == 40
      assert Enum.count(ids, &(&1 == "prepush:c7:r7")) == 1
      assert "serve:c7:rel7" in ids
    end
  end

  describe "deployment/FR-359/S4" do
    @describetag scenario: "deployment/FR-359/S4"

    test "a run the earlier boot left unfinished is lost, naming the boot; ended and current runs are not",
         ctx do
      boot1 = [{"LAGRANGE_VERDICT_BOOT", "boot1"}]
      {_, 0} = run(ctx, @writer, ~w(started prepush aaa r1 repo=demo), boot1)
      {_, 0} = run(ctx, @writer, ~w(started prepush bbb r2 repo=demo), boot1)
      {_, 0} = run(ctx, @writer, ~w(end prepush bbb r2 0 repo=demo), boot1)

      boot2 = [{"LAGRANGE_VERDICT_BOOT", "boot2"}]
      {_, 0} = run(ctx, @writer, ~w(started prepush ccc r3 repo=demo), boot2)
      {_, 0} = run(ctx, @writer, ~w(boot boot2), boot2)
      {_, 0} = run(ctx, @writer, ~w(boot boot2), boot2)

      assert [ended, lost] = verdicts(ctx)
      assert ended["id"] == "prepush:bbb:r2" and ended["status"] == "green"
      assert lost["id"] == "prepush:aaa:r1"
      assert lost["status"] == "lost"
      assert lost["boot"] == "boot2"
      assert lost["repo"] == "demo"
    end
  end

  describe "deployment/FR-359/S5" do
    @describetag scenario: "deployment/FR-359/S5"

    test "a reader resuming after R prints the rows written since and waits for the next", ctx do
      {_, 0} = run(ctx, @writer, ~w(end prepush aaa r1 0))
      {_, 0} = run(ctx, @writer, ~w(end prepush bbb r2 1))
      {_, 0} = run(ctx, @writer, ~w(end prepush ccc r3 0))
      {_, 0} = run(ctx, @writer, ~w(end serve ddd r4 1))

      port = follow(ctx, ["--after", "prepush:bbb:r2"])

      assert %{"id" => "prepush:ccc:r3"} = next_row(port)
      assert %{"id" => "serve:ddd:r4"} = next_row(port)
      assert next_row(port, 300) == :none

      {_, 0} = run(ctx, @writer, ~w(end prepush eee r5 0))
      assert %{"id" => "prepush:eee:r5"} = next_row(port)
    end

    test "a reader asked to resume after a row the stream lacks says so", ctx do
      {_, 0} = run(ctx, @writer, ~w(end prepush aaa r1 0))
      assert {out, 2} = run(ctx, @reader, ["--after", "nope"])
      assert out =~ "no row nope"
    end
  end
end
