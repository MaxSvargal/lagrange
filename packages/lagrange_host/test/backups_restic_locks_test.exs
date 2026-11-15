defmodule LagrangeHost.BackupsResticLocksTest do
  @moduledoc """
  The role's restic steps share one repository: a drill's restore holds a shared lock for hours, a
  snapshot runs hourly, a prune weekly. Runs the rendered scripts on a stub that answers locks as
  restic 0.16.4 does: forget, prune and check are refused by any lock, the rest by an exclusive one.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @backups Path.join(@roles, "backups")

  @restic """
  #!/bin/sh
  echo "restic $*" >>"$RESTIC_LOG"
  retries=no
  if [ "$1" = --retry-lock ]; then
    retries=yes
    shift 2
  fi
  read -r held fate <"$RESTIC_HELD"
  case "$1:$held" in
  forget:shared | prune:shared | check:shared | *:exclusive)
    if [ "$retries:$fate" != yes:released ]; then
      echo "unable to create lock in backend: repository is already locked by PID 1 by root" >&2
      exit 1
    fi
    ;;
  esac
  """

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "restic"), @restic)
    File.chmod!(Path.join(bin, "restic"), 0o755)
    %{bin: bin, env_file: Path.join(dir, "restic.env")}
  end

  defp render(ctx, template, vars \\ []) do
    dest = Path.join(ctx.tmp_dir, template)

    defaults =
      for role <- ~w(platform storage backups), do: "@#{@roles}/#{role}/defaults/main.yml"

    known = [
      "lagrange_product=demo",
      "lagrange_pg_version=18",
      "lagrange_db_socket=/run/postgresql",
      "lagrange_backup_restic_env=#{ctx.env_file}",
      ~s({"lagrange_db_clusters": [{"name": "tenants", "role": "tenants", "port": 5433}]})
    ]

    {out, status} =
      System.cmd(
        @render,
        [Path.join("#{@backups}/templates", template), dest] ++ defaults ++ known ++ vars,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.chmod!(dest, 0o755)
    dest
  end

  defp run(ctx, script, held, args \\ []) do
    File.write!(Path.join(ctx.tmp_dir, "held"), held <> "\n")
    File.write!(ctx.env_file, "")
    log = Path.join(ctx.tmp_dir, "restic.log")
    File.rm(log)

    {out, status} =
      System.cmd(script, args,
        env: [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"RESTIC_LOG", log},
          {"RESTIC_HELD", Path.join(ctx.tmp_dir, "held")}
        ],
        stderr_to_stdout: true
      )

    {status, File.read!(log) |> String.split("\n", trim: true), out}
  end

  @tag subject: "LagrangeHost/files-snapshot-beside-a-drill"
  test "an hourly snapshot beside a drill restore backs up, takes no exclusive lock and exits clean",
       ctx do
    one = render(ctx, "product-files-snapshot.j2")

    assert {0, ["restic --retry-lock 6h backup --one-file-system /var/lib/demo/tenants"], _} =
             run(ctx, one, "shared stale")

    two =
      render(ctx, "product-files-snapshot.j2", [
        ~s({"lagrange_products": [{"name": "demo"}, {"name": "shop"}]})
      ])

    assert {0, ["restic --retry-lock 6h backup --one-file-system"], _} =
             run(ctx, two, "shared stale")
  end

  @tag subject: "LagrangeHost/files-snapshot-waits-out-a-prune"
  test "a snapshot started while a prune holds the repository waits for it", ctx do
    assert {0, [_backup], _} =
             run(ctx, render(ctx, "product-files-snapshot.j2"), "exclusive released")
  end

  @tag subject: "LagrangeHost/files-prune-applies-retention"
  test "the weekly prune waits past a drill restore, then forgets, prunes and checks", ctx do
    assert {0, steps, _} = run(ctx, render(ctx, "product-files-prune.j2"), "shared released")

    assert steps == [
             "restic --retry-lock 6h forget --keep-hourly 48 --keep-daily 35",
             "restic --retry-lock 6h prune",
             "restic --retry-lock 6h check"
           ]
  end

  @tag subject: "LagrangeHost/restic-stale-lock-fails"
  test "a lock that never clears fails the script at the step that waited for it", ctx do
    assert {status, [_forget], out} =
             run(ctx, render(ctx, "product-files-prune.j2"), "shared stale")

    assert status != 0
    assert out =~ "already locked"

    assert {status, [_backup], out} =
             run(ctx, render(ctx, "product-files-snapshot.j2"), "exclusive stale")

    assert status != 0
    assert out =~ "already locked"
  end

  @tag subject: "LagrangeHost/files-prune-signal"
  test "a failed prune keeps its own signal, so the next hourly ok does not clear it" do
    units = YamlElixir.read_from_file!("#{@backups}/defaults/main.yml")["lagrange_backup_units"]
    signal = fn name -> Enum.find(units, &(&1["name"] == name))["signal"] end

    assert signal.("files-snapshot") == "files-snapshot"
    assert signal.("files-prune") == "files-prune"
  end

  @tag subject: "LagrangeHost/restore-files-waits-for-a-lock"
  test "an operator restore of files waits out a prune instead of failing", ctx do
    restore = render(ctx, "product-restore.j2", [~s({"lagrange_products": [{"name": "demo"}]})])
    to = Path.join(ctx.tmp_dir, "restored")

    assert {0, [step], _} = run(ctx, restore, "exclusive released", ~w(files --to #{to}))
    assert step == "restic --retry-lock 6h restore latest --target #{to}"
  end

  @tag subject: "LagrangeHost/drill-restore-keeps-its-lock"
  test "the drill restore waits for a lock and holds one", ctx do
    assert File.read!(render(ctx, "product-restore-drill.j2")) =~
             ~s|run(["restic", "--retry-lock", "6h", "restore", "latest", "--target", target], env=env)|
  end

  @tag subject: "LagrangeHost/every-restic-step-names-its-lock"
  test "every restic step in the role waits for its lock, and only the config read of a converge skips one" do
    steps =
      for file <- Path.wildcard("#{@backups}/{templates,tasks}/*"),
          line <- String.split(File.read!(file), "\n"),
          line =~ ~r/\brestic\b.*\b(backup|forget|prune|check|restore|cat)\b/ do
        String.trim(line)
      end

    assert length(steps) == 9, inspect(steps)

    for step <-
          steps --
            [
              ~s(ansible.builtin.shell: set -a && . {{ lagrange_backup_restic_env }} && restic --no-lock cat config)
            ] do
      assert step =~ "--retry-lock", step
      refute step =~ "--no-lock", step
    end
  end

  @restic_locks """
  #!/bin/sh
  echo "restic $*" >>"$RESTIC_LOG"
  retries=no
  if [ "$1" = --retry-lock ]; then
    retries=yes
    shift 2
  fi
  read -r held fate holder <"$RESTIC_HELD"
  case "$*" in
  *--no-lock*) nolock=yes ;;
  *) nolock=no ;;
  esac
  case "$1" in
  unlock)
    case "${holder:-live}" in
    broken)
      echo "Fatal: unable to open repository" >&2
      exit 1
      ;;
    dead) echo "none released live" >"$RESTIC_HELD" ;;
    esac
    exit 0
    ;;
  list)
    if [ "$held" != none ]; then echo lock0123abcd; fi
    exit 0
    ;;
  cat)
    echo '{"time":"2026-11-13T20:30:01.5+03:00","exclusive":false,"hostname":"axonn","username":"root","pid":1271334,"uid":0,"gid":0}'
    exit 0
    ;;
  esac
  case "$1:$held:$nolock" in
  forget:shared:no | prune:shared:no | check:shared:no | *:exclusive:no)
    if [ "$retries:$fate" != yes:released ]; then
      echo "unable to create lock in backend: repository is already locked by PID 1 by root" >&2
      exit 1
    fi
    ;;
  esac
  """

  defp locked(ctx) do
    File.write!(Path.join(ctx.bin, "restic"), @restic_locks)
    File.write!(Path.join(ctx.bin, "logger"), "#!/bin/sh\necho \"$*\" >>\"$LOGGER_LOG\"\n")
    File.chmod!(Path.join(ctx.bin, "logger"), 0o755)
    File.mkdir_p!(Path.join(ctx.tmp_dir, "state"))
    ctx
  end

  defp render_locked(ctx, template) do
    locked(ctx)

    render(ctx, template, [
      "lagrange_backup_state_dir=#{ctx.tmp_dir}/state",
      "lagrange_backup_unlock=#{ctx.tmp_dir}/product-restic-unlock.j2"
    ])
  end

  defp run_locked(ctx, script, held) do
    for file <- [
          "restic.log",
          "logger.log",
          "state/files-prune.detail",
          "state/files-snapshot.detail"
        ],
        do: File.rm(Path.join(ctx.tmp_dir, file))

    File.write!(Path.join(ctx.tmp_dir, "held"), held <> "\n")
    File.write!(ctx.env_file, "")

    {out, status} =
      System.cmd(script, [],
        env: [
          {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
          {"RESTIC_LOG", Path.join(ctx.tmp_dir, "restic.log")},
          {"LOGGER_LOG", Path.join(ctx.tmp_dir, "logger.log")},
          {"RESTIC_HELD", Path.join(ctx.tmp_dir, "held")}
        ],
        stderr_to_stdout: true
      )

    {status, steps(calls(ctx)), out}
  end

  # The restic calls of the backup steps, without the unlock helper's own reads.
  defp steps(lines), do: Enum.reject(lines, &(&1 =~ "--no-lock" or &1 =~ "restic unlock"))

  defp calls(ctx) do
    case File.read(Path.join(ctx.tmp_dir, "restic.log")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp logged(ctx) do
    case File.read(Path.join(ctx.tmp_dir, "logger.log")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  @tag scenario: "deployment/FR-411/S1"
  @tag subject: "LagrangeHost/files-prune-clears-a-dead-holders-lock"
  test "a lock whose holder is gone is cleared and named, then forget, prune and check run",
       ctx do
    helper = render_locked(ctx, "product-restic-unlock.j2")
    assert File.exists?(helper)

    assert {0, steps, _} =
             run_locked(ctx, render_locked(ctx, "product-files-prune.j2"), "shared released dead")

    assert steps == [
             "restic --retry-lock 6h forget --keep-hourly 48 --keep-daily 35",
             "restic --retry-lock 6h prune",
             "restic --retry-lock 6h check"
           ]

    assert [line] = logged(ctx)

    assert line ==
             "-t demo-backup -p user.warning signal=files-prune state=lock-cleared lock=lock0123abcd pid=1271334 host=axonn created=2026-11-13T20:30:01.5+03:00"
  end

  @tag scenario: "deployment/FR-411/S2"
  @tag subject: "LagrangeHost/files-prune-keeps-a-live-lock"
  test "a lock whose holder is alive is kept, nothing is logged, and forget waits for it", ctx do
    render_locked(ctx, "product-restic-unlock.j2")

    assert {0, [forget | _] = steps, _} =
             run_locked(ctx, render_locked(ctx, "product-files-prune.j2"), "shared released live")

    assert forget == "restic --retry-lock 6h forget --keep-hourly 48 --keep-daily 35"
    assert length(steps) == 3
    assert logged(ctx) == []
    assert File.read!(Path.join(ctx.tmp_dir, "held")) == "shared released live\n"
  end

  @tag scenario: "deployment/FR-411/S3"
  @tag subject: "LagrangeHost/restic-unlock-failure-names-its-cause"
  test "an unlock that fails stops the prune and the snapshot with the cause in the detail file",
       ctx do
    render_locked(ctx, "product-restic-unlock.j2")

    for {template, signal} <- [
          {"product-files-prune.j2", "files-prune"},
          {"product-files-snapshot.j2", "files-snapshot"}
        ] do
      assert {status, steps, _} =
               run_locked(ctx, render_locked(ctx, template), "shared released broken")

      assert status != 0
      assert steps == []

      assert File.read!(Path.join(ctx.tmp_dir, "state/#{signal}.detail")) ==
               "restic unlock failed: Fatal: unable to open repository\n"
    end
  end

  @tag scenario: "deployment/FR-411/S4"
  @tag subject: "LagrangeHost/unlock-never-widens-removal"
  test "no script passes --remove-all, and the helper runs once before each locking step", ctx do
    helper = render_locked(ctx, "product-restic-unlock.j2")
    prune = render_locked(ctx, "product-files-prune.j2")
    snapshot = render_locked(ctx, "product-files-snapshot.j2")

    for script <- [helper, prune, snapshot], do: refute(File.read!(script) =~ "remove-all")

    for line <- String.split(File.read!(helper), "\n"), line =~ ~r/restic (list|cat)/ do
      assert line =~ "--no-lock", line
    end

    order = fn script ->
      assert {0, _, _} = run_locked(ctx, script, "none released live")

      for line <- calls(ctx),
          tag = Enum.find(~w(unlock backup forget prune check), &(line =~ ~r/restic .*\b#{&1}\b/)),
          do: tag
    end

    assert order.(snapshot) == ~w(unlock backup)
    assert order.(prune) == ~w(unlock forget unlock prune unlock check)
  end
end
