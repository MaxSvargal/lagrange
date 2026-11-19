defmodule Lagrange.Hosting.MaterializedAppSelfRepairTest do
  @moduledoc """
  The start scripts migrate before serving after a live deployment
  (`sandbox/FR-316`) and rebuild a dependency whose build failed, once
  (`sandbox/FR-317`). They run under a real `sh` against a fake `mix` that
  records each call; the server's launch runs in the foreground so the
  script returns when it ends.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.StartRepair

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(tmp, "mix.exs"), "")

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    echo "$*" >> #{tmp}/calls
    case "$*" in
      *deps.get*) exit 0;;
      *ash.migrate*)
        echo "${MIX_ENV:-unset}" >> #{tmp}/migrate-env
        [ -p #{tmp}/gate ] && cat #{tmp}/gate >/dev/null
        [ -f #{tmp}/fail-migrate ] && { echo "** (Postgrex.Error) column missing for postgres://app:hunter2@db/app"; exit 1; }
        exit 0;;
      *phx.server*|run*)
        [ -f #{tmp}/late-foo ] && {
          echo "[info] Running AppWeb.Endpoint with Bandit 1.13.1 at 0.0.0.0:4000 (http)"
          echo "** (Mix) Could not compile dependency :foo"; exit 1; }
        [ -d _build/dev/lib/foo ] && [ -f #{tmp}/broken-foo ] && {
          echo "** (Mix) Could not compile dependency :foo, \\"mix compile\\" failed."; exit 1; }
        [ -f #{tmp}/fail-serve ] && { echo "** (RuntimeError) boom"; exit 1; }
        exit 0;;
      *compile*) [ -f #{tmp}/fail-compile ] && { echo "== Compilation error in file lib/a.ex =="; exit 1; }; exit 0;;
    esac
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    File.write!(Path.join(bin, "timeout"), """
    #!/bin/sh
    [ -f #{tmp}/hang-migrate ] && { echo "migrating..."; exit 124; }
    shift
    exec "$@"
    """)

    File.chmod!(Path.join(bin, "timeout"), 0o755)
    %{bin: bin, log: Path.join(tmp, "app.log")}
  end

  describe "sandbox/FR-316 a start after a live deployment migrates first" do
    @tag subject: "sandbox/FR-316/S1"
    test "the pending migrations run before the server", ctx do
      assert {"started\n", 0} = run(ctx, root(ctx, migrate: true))

      assert [compile, migrate, serve] = calls(ctx)
      assert compile =~ "compile"
      assert migrate =~ "ash.migrate"
      assert serve == "phx.server"
    end

    @tag subject: "sandbox/FR-316/S2"
    test "a migration that fails still starts the server and keeps its output", ctx do
      flag(ctx, "fail-migrate")

      assert {"started\n", 0} = run(ctx, root(ctx, migrate: true))

      assert List.last(calls(ctx)) == "phx.server"
      log = File.read!(ctx.log)
      assert log =~ "** (Postgrex.Error) column missing"
      assert log =~ "the pending migrations failed at the start; the server starts"

      {output, 0} = read_note(ctx)
      detail = StartRepair.detail(output)
      assert detail =~ "migration_failed\n** (Postgrex.Error) column missing"
      assert detail =~ "postgres://app:[REDACTED]@db"
      refute detail =~ "hunter2"
      assert {_nothing, status} = read_note(ctx)
      assert status != 0
    end

    @tag subject: "sandbox/FR-316/S2"
    test "a migration that outlasts its limit still starts the server", ctx do
      flag(ctx, "hang-migrate")

      assert {"started\n", 0} = run(ctx, root(ctx, migrate: true))

      assert List.last(calls(ctx)) == "phx.server"
      {output, 0} = read_note(ctx)
      assert output =~ "did not finish in 300 s"

      assert File.read!(ctx.log) =~
               "the pending migrations failed at the start; the server starts on the database as it is; status 124"
    end

    @tag subject: "sandbox/FR-316/S1"
    test "the start returns while the migrations still run", ctx do
      fifo = Path.join(ctx.tmp_dir, "gate")
      {_, 0} = System.cmd("mkfifo", [fifo])

      script =
        ctx |> root(migrate: true) |> String.replace(~s|) >>"$log" 2>&1|, ~s|) >>"$log" 2>&1 \&|)

      assert {"started\n", 0} = run(ctx, script)
      refute "phx.server" in calls(ctx)

      File.write!(fifo, "")
    end

    @tag subject: "sandbox/FR-316/S2"
    test "a slot whose release fails migrates once and records the failure", ctx do
      flag(ctx, "fail-migrate")
      release = Path.join(ctx.tmp_dir, ".slots/b/_release/bin")
      File.mkdir_p!(release)
      File.write!(Path.join(release, "lagrange_site"), "#!/bin/sh\nexit 1\n")
      File.chmod!(Path.join(release, "lagrange_site"), 0o755)

      assert {"started\n", 0} = ctx |> slot(migrate: true) |> run(ctx)

      assert Enum.count(calls(ctx), &(&1 =~ "ash.migrate")) == 1
      assert File.read!(Path.join(ctx.tmp_dir, "migrate-env")) == "prod\n"
      assert List.last(calls(ctx)) =~ "run --no-compile"
      assert {output, 0} = read_note(ctx, "b")
      assert output =~ "column missing"
    end

    @tag subject: "sandbox/FR-316/S4"
    test "a start whose deployments cannot be read says so and does not migrate", ctx do
      assert {"started\n", 0} = run(ctx, root(ctx, migrate: :unreadable))

      assert calls(ctx) == ["phx.server"]
      assert File.read!(ctx.log) =~ "the deployments could not be read"
    end

    test "a detail keeps the end of long or broken output" do
      detail =
        StartRepair.detail(String.duplicate("a", 5_000) <> <<0xE2, 0x82>> <> "token=abc123")

      assert String.valid?(detail)
      assert String.length(detail) < 4_100
      assert detail =~ "token=[REDACTED]"
    end

    @tag subject: "sandbox/FR-316/S3"
    test "a compile that fails still starts the server, which shows the error", ctx do
      flag(ctx, "fail-compile")

      assert {"started\n", 0} = run(ctx, root(ctx, migrate: true))

      calls = calls(ctx)
      refute Enum.any?(calls, &(&1 =~ "ash.migrate"))
      assert List.last(calls) == "phx.server"
    end

    @tag subject: "sandbox/FR-316/S4"
    test "a start with no live deployment does not migrate", ctx do
      assert {"started\n", 0} = run(ctx, root(ctx, migrate: false))
      assert calls(ctx) == ["phx.server"]

      slot = ctx |> slot(migrate: false) |> run(ctx)
      assert {"started\n", 0} = slot
      refute Enum.any?(calls(ctx), &(&1 =~ "ash.migrate"))
    end

    @tag subject: "sandbox/FR-316/S1"
    test "a slot migrates before it launches", ctx do
      assert {"started\n", 0} = ctx |> slot(migrate: true) |> run(ctx)

      assert [_compile, migrate, launch] = Enum.reject(calls(ctx), &(&1 =~ "deps.get"))
      assert migrate =~ "ash.migrate"
      assert launch =~ "run --no-compile"
      assert File.read!(Path.join(ctx.tmp_dir, "migrate-env")) == "unset\n"
    end
  end

  describe "sandbox/FR-317 a dependency whose build failed is rebuilt once" do
    @tag subject: "sandbox/FR-317/S1"
    test "the root removes the dependency builds and starts again", ctx do
      flag(ctx, "broken-foo")
      for env <- ~w(dev test), do: File.mkdir_p!(Path.join(ctx.tmp_dir, "_build/#{env}/lib/foo"))
      File.mkdir_p!(Path.join(ctx.tmp_dir, "_build/dev/lib/bar"))

      assert {"started\n", 0} = run(ctx, root(ctx, migrate: false))

      assert calls(ctx) == ["phx.server", "phx.server"]
      refute File.exists?(Path.join(ctx.tmp_dir, "_build/dev/lib/foo"))
      refute File.exists?(Path.join(ctx.tmp_dir, "_build/test/lib/foo"))
      assert File.exists?(Path.join(ctx.tmp_dir, "_build/dev/lib/bar"))
      assert File.read!(ctx.log) =~ "failed to build, retrying once: foo"
    end

    @tag subject: "sandbox/FR-317/S1"
    test "a slot removes the dependency builds and launches again", ctx do
      flag(ctx, "broken-foo")
      slot_dir = Path.join(ctx.tmp_dir, ".slots/b")
      File.mkdir_p!(Path.join(slot_dir, "_build/dev/lib/foo"))

      assert {"started\n", 0} = ctx |> slot(migrate: false) |> run(ctx)

      launches = Enum.filter(calls(ctx), &(&1 =~ "run --no-compile"))
      assert length(launches) == 2
      refute File.exists?(Path.join(slot_dir, "_build/dev/lib/foo"))
      refute File.exists?(Path.join(slot_dir, "_build/published/lib/foo"))
    end

    @tag subject: "sandbox/FR-317/S2"
    test "a dependency named after the server booted is not rebuilt", ctx do
      flag(ctx, "late-foo")
      File.mkdir_p!(Path.join(ctx.tmp_dir, "_build/dev/lib/foo"))

      assert {"started\n", 0} = run(ctx, root(ctx, migrate: false))

      assert calls(ctx) == ["phx.server"]
      assert File.exists?(Path.join(ctx.tmp_dir, "_build/dev/lib/foo"))
    end

    @tag subject: "sandbox/FR-317/S2"
    test "a failure that names no dependency is not retried", ctx do
      flag(ctx, "fail-serve")
      File.mkdir_p!(Path.join(ctx.tmp_dir, "_build/dev/lib/foo"))

      assert {"started\n", 0} = run(ctx, root(ctx, migrate: false))

      assert calls(ctx) == ["phx.server"]
      assert File.exists?(Path.join(ctx.tmp_dir, "_build/dev/lib/foo"))
      refute File.read!(ctx.log) =~ "retrying once"
    end
  end

  defp root(ctx, opts),
    do: foreground(MaterializedApp.start_script(ctx.tmp_dir, opts), :root, ctx)

  defp slot(ctx, opts) do
    File.mkdir_p!(Path.join(ctx.tmp_dir, ".slots/b"))

    "b"
    |> MaterializedApp.slot_script(4101, opts)
    |> String.replace("/workspace", ctx.tmp_dir)
    |> foreground("b", ctx)
  end

  defp foreground(script, slot, ctx) do
    script
    |> String.replace(MaterializedApp.log_path(slot), ctx.log)
    |> String.replace(~s|) >>"$log" 2>&1 &|, ~s|) >>"$log" 2>&1|)
  end

  defp run(script, ctx) when is_binary(script), do: run(ctx, script)

  defp run(ctx, script) do
    System.cmd("sh", ["-c", "exec 2>>#{ctx.tmp_dir}/stderr\n" <> script],
      # A gate exports `MIX_ENV`; the scripts must be judged on what they set.
      env: [{"PATH", ctx.bin <> ":" <> System.get_env("PATH")}, {"MIX_ENV", nil}]
    )
  end

  defp read_note(ctx, slot \\ :root) do
    slot
    |> StartRepair.read_command()
    |> String.replace("/workspace", ctx.tmp_dir)
    |> then(&System.cmd("sh", ["-c", &1], stderr_to_stdout: true))
  end

  defp flag(ctx, name), do: File.write!(Path.join(ctx.tmp_dir, name), "")

  defp calls(ctx) do
    ctx.tmp_dir
    |> Path.join("calls")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.reject(&(&1 =~ "deps.get"))
  end
end
