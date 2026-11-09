defmodule Lagrange.Hosting.MixCommandTest do
  @moduledoc "`agents/FR-354`: a mix step skips a dependency check nothing invalidated."
  use ExUnit.Case, async: true

  @moduletag slow: "runs the mix step in a shell"

  alias Lagrange.Hosting.MixCommand

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @skipped "do deps.loadpaths --no-deps-check + "

  setup %{tmp_dir: tmp} do
    bin = Path.join(tmp, "bin")
    app = Path.join(tmp, "app")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(app, "vendor/axonn_kit"))
    File.mkdir_p!(Path.join(app, "deps/ash"))
    File.write!(Path.join(app, "mix.exs"), "defmodule App.MixProject do end\n")
    File.write!(Path.join(app, "mix.lock"), "%{ash: 1}\n")
    File.write!(Path.join(app, "vendor/axonn_kit/mix.exs"), "kit\n")

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    echo "$*" >> calls
    echo "mix said $*"
    if [ "$1" = "deps.get" ]; then
      rm -f _build/*/lib/*/.mix/compile.elixir_scm
      [ -n "$FAKE_VENDOR" ] && echo "$FAKE_VENDOR" > vendor/axonn_kit/mix.exs
    fi
    exit ${FAKE_STATUS:-0}
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    %{app: app, bin: bin}
  end

  defp run(ctx, command, opts \\ [], status \\ 0, vendor \\ nil) do
    System.cmd("sh", ["-c", MixCommand.command(command, opts)],
      cd: ctx.app,
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"FAKE_STATUS", "#{status}"},
        {"FAKE_VENDOR", vendor},
        {"MIX_ENV", nil}
      ],
      stderr_to_stdout: true
    )
  end

  defp calls(ctx),
    do: ctx.app |> Path.join("calls") |> File.read!() |> String.split("\n", trim: true)

  @tag subject: "Lagrange.Hosting.MixCommand/second-step-skips-check-agents-fr-354"
  test "the second step skips the check (agents/FR-354/S1)", ctx do
    assert {"mix said ash.migrate\n", 0} = run(ctx, "mix ash.migrate")
    assert {"mix said " <> @skipped <> "compile\n", 0} = run(ctx, "mix compile")

    assert calls(ctx) == ["ash.migrate", @skipped <> "compile"]
  end

  @tag subject: "Lagrange.Hosting.MixCommand/changed-lock-vendored-file-dependency-brings-check"
  test "a changed lock, vendored file or dependency brings the check back (agents/FR-354/S2)",
       ctx do
    changes = [
      fn -> File.write!(Path.join(ctx.app, "mix.lock"), "%{ash: 2}\n") end,
      fn -> File.write!(Path.join(ctx.app, "vendor/axonn_kit/mix.exs"), "kit 2\n") end,
      fn -> File.mkdir_p!(Path.join(ctx.app, "deps/req")) end,
      fn -> File.write!(Path.join(ctx.app, "mix.exs"), "changed\n") end
    ]

    run(ctx, "mix compile")

    for change <- changes do
      change.()
      run(ctx, "mix compile")
      run(ctx, "mix compile")
    end

    assert calls(ctx) ==
             ["compile"] ++ List.flatten(List.duplicate(["compile", @skipped <> "compile"], 4))
  end

  @tag subject: "Lagrange.Hosting.MixCommand/failed-full-check-remembered-agents-fr-354"
  test "a failed full check is not remembered (agents/FR-354/S3)", ctx do
    assert {_output, 3} = run(ctx, "mix compile", [], 3)
    assert {_output, 0} = run(ctx, "mix compile")

    assert calls(ctx) == ["compile", "compile"]
  end

  @tag subject: "Lagrange.Hosting.MixCommand/test-environment-checks-own-agents-fr-354"
  test "the test environment checks on its own (agents/FR-354/S4)", ctx do
    run(ctx, "mix compile")
    run(ctx, "mix test", env: "test", launcher: "MIX_ENV=test mix")
    run(ctx, "mix test", env: "test", launcher: "MIX_ENV=test mix")

    assert calls(ctx) == ["compile", "test", @skipped <> "test"]
  end

  @tag subject: "Lagrange.Hosting.MixCommand/skipped-step-answers-own-status"
  test "a skipped step answers its own status", ctx do
    run(ctx, "mix compile")

    assert {"mix said " <> @skipped <> "compile\n", 1} = run(ctx, "mix compile", [], 1)
  end

  @tag subject: "Lagrange.Hosting.MixCommand/updating-dependencies-hex-tasks-left-they"
  test "updating dependencies and Hex tasks are left as they are" do
    for command <- ["mix deps.update req", "mix hex.audit"],
        do: assert(MixCommand.command(command) == command)
  end

  defp built(ctx) do
    manifest = Path.join(ctx.app, "_build/dev/lib/ash/.mix/compile.elixir_scm")
    File.mkdir_p!(Path.dirname(manifest))
    File.write!(manifest, "built")
    manifest
  end

  @tag subject: [
         "Lagrange.Hosting.MixCommand/fetching-dependencies-changed-nothing-keeps-their",
         "agents/FR-490/S1"
       ]
  test "fetching dependencies that changed nothing keeps their builds", ctx do
    manifest = built(ctx)

    assert {"mix said deps.get\n", 0} = run(ctx, "mix deps.get")
    assert File.read!(manifest) == "built"
  end

  @tag subject: [
         "Lagrange.Hosting.MixCommand/fetching-dependencies-changed-vendored-code-rebuilds",
         "agents/FR-490/S2"
       ]
  test "fetching dependencies that changed vendored code rebuilds", ctx do
    manifest = built(ctx)

    assert {_output, 0} = run(ctx, "mix deps.get", [], 0, "kit 2")
    refute File.exists?(manifest)
  end

  @tag subject: "Lagrange.Hosting.MixCommand/failed-fetch-answers-own-status"
  test "a failed fetch answers its own status and keeps nothing it removed", ctx do
    manifest = built(ctx)

    assert {_output, 2} = run(ctx, "mix deps.get", [], 2)
    refute File.exists?(manifest)
  end
end
