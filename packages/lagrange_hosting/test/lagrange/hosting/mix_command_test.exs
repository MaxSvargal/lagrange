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
    File.mkdir_p!(Path.join(app, "vendor/acme_kit"))
    File.mkdir_p!(Path.join(app, "deps/ash"))
    File.write!(Path.join(app, "mix.exs"), "defmodule App.MixProject do end\n")
    File.write!(Path.join(app, "mix.lock"), "%{ash: 1}\n")
    File.write!(Path.join(app, "vendor/acme_kit/mix.exs"), "kit\n")

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    echo "$*" >> calls
    echo "mix said $*"
    if [ "$1" = "deps.get" ]; then
      rm -f _build/*/lib/*/.mix/compile.elixir_scm
      [ -n "$FAKE_VENDOR" ] && echo "$FAKE_VENDOR" > vendor/acme_kit/mix.exs
    fi
    if [ "$1" = "do" ] && [ -n "$FAKE_SKIPPED_SAYS" ]; then
      echo "$FAKE_SKIPPED_SAYS" >&2
      exit 1
    fi
    exit ${FAKE_STATUS:-0}
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    %{app: app, bin: bin}
  end

  defp run(ctx, command, opts \\ [], status \\ 0, vendor \\ nil, skipped_says \\ nil) do
    System.cmd("sh", ["-c", MixCommand.command(command, opts)],
      cd: ctx.app,
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"FAKE_STATUS", "#{status}"},
        {"FAKE_VENDOR", vendor},
        {"FAKE_SKIPPED_SAYS", skipped_says},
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
      fn -> File.write!(Path.join(ctx.app, "vendor/acme_kit/mix.exs"), "kit 2\n") end,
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

  @raced [
    "Waiting for lock on the build directory (held by process 23425)\n" <>
      "error: module Iter is not loaded and could not be found",
    "== Compilation error in file lib/app/accounts/user.ex ==\n" <>
      "** (UndefinedFunctionError) function Spark.Dsl.Extension.get_persisted/2 is undefined"
  ]

  @tag scenario: "agents/FR-548/S1"
  test "a skipped step that raced another build runs again with the check", ctx do
    for said <- @raced do
      File.rm_rf!(Path.join(ctx.app, "calls"))
      run(ctx, "mix compile")

      assert {output, 0} = run(ctx, "mix ash.codegen add_users", [], 0, nil, said)
      assert output =~ "mix said ash.codegen add_users\n"
      refute output =~ "Iter"

      assert calls(ctx) |> Enum.drop(1) == [
               @skipped <> "ash.codegen add_users",
               "ash.codegen add_users"
             ]

      assert {_output, 0} = run(ctx, "mix compile")
      assert List.last(calls(ctx)) == @skipped <> "compile"
    end
  end

  @tag scenario: "agents/FR-548/S2"
  test "a raced step that fails again answers the rerun's status and output", ctx do
    run(ctx, "mix compile")

    assert {output, 2} = run(ctx, "mix test", [], 2, nil, hd(@raced))
    assert output =~ "mix said test\n"
    assert calls(ctx) == ["compile", @skipped <> "test", "test"]
    run(ctx, "mix compile")
    assert List.last(calls(ctx)) == "compile"
  end

  @tag scenario: "agents/FR-548/S3"
  test "a skipped step that failed on its own is not run again", ctx do
    run(ctx, "mix compile")

    assert {output, 1} =
             run(ctx, "mix test", [], 0, nil, "1 test, 1 failure\n** (UndefinedFunctionError)")

    assert output =~ "1 test, 1 failure"
    assert calls(ctx) == ["compile", @skipped <> "test"]
  end

  @tag subject: "Lagrange.Hosting.MixCommand/build-cut-short-is-rebuilt"
  test "a failed step that left a dependency build cut short rebuilds it", ctx do
    for marked? <- [true, false] do
      File.rm_rf!(Path.join(ctx.app, "calls"))
      File.rm_rf!(Path.join(ctx.app, "_build"))
      if marked?, do: run(ctx, "mix compile")
      ebin = Path.join(ctx.app, "_build/dev/lib/ash_postgres/ebin")
      File.mkdir_p!(ebin)
      File.write!(Path.join(ebin, "ash_postgres.app"), app_file(["Elixir.A", "Elixir.B"]))
      File.write!(Path.join(ebin, "Elixir.A.beam"), "")

      assert {output, 1} = run(ctx, "mix compile", [], 1)
      assert output =~ "a dependency build was cut short"
      refute File.exists?(Path.dirname(ebin))
      assert List.last(calls(ctx)) == "compile"
    end
  end

  @tag subject: "Lagrange.Hosting.MixCommand/complete-build-is-kept"
  test "a failed step keeps a complete dependency build and does not run again", ctx do
    ebin = Path.join(ctx.app, "_build/dev/lib/ash_postgres/ebin")
    File.mkdir_p!(ebin)
    File.write!(Path.join(ebin, "ash_postgres.app"), app_file(["Elixir.A"]))
    File.write!(Path.join(ebin, "Elixir.A.beam"), "")

    assert {output, 1} = run(ctx, "mix compile", [], 1)
    refute output =~ "cut short"
    assert File.exists?(Path.join(ebin, "Elixir.A.beam"))
    assert calls(ctx) == ["compile"]
  end

  defp app_file(modules) do
    listed = Enum.map_join(modules, ",\n    ", &"'#{&1}'")
    "{application,ash_postgres,\n  [{vsn,\"2.0.0\"},\n   {modules,[#{listed}]}]}.\n"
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
