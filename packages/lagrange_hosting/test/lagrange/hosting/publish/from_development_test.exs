defmodule Lagrange.Hosting.Publish.FromDevelopmentTest do
  @moduledoc "`Phases.from_development/1`: a deploy starts from the development build (`sandbox/FR-253`)."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Publish.Phases

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    source = Path.join(tmp, "development")
    target = Path.join(tmp, "production")

    for {path, body} <- [
          {"mix.exs", "def project, do: [app: :todo_app, version: \"0.1.0\"]"},
          {"mix.lock", ~s(%{"bandit" => {:hex, :bandit, "1.12.5"}})},
          {"deps/bandit/mix.exs", "bandit"},
          {"_build/dev/lib/bandit/ebin/bandit.app", "built"},
          {"_build/dev/lib/todo_app/ebin/todo_app.app", "stale"},
          {"_build/test/lib/bandit/ebin/bandit.app", "test"}
        ] do
      write(source, path, body)
    end

    write(target, ".slots/a/mix.lock", File.read!(Path.join(source, "mix.lock")))

    run = %{
      world: %{source_workspace: source, target_workspace: target},
      slot: "a",
      deployment: %{id: "d-1"}
    }

    {:ok, run: run, slot: Path.join(target, ".slots/a")}
  end

  @tag subject: [
         "Lagrange.Hosting.Publish.Phases/matching-lock-seeds-dependencies-not-app-or-its-tests",
         "sandbox/FR-253/S1"
       ]
  test "a matching lock seeds the dependencies, not the app or its tests",
       ctx do
    assert :ok = Phases.from_development(ctx.run)

    assert File.read!(Path.join(ctx.slot, "deps/bandit/mix.exs")) == "bandit"
    assert File.read!(Path.join(ctx.slot, "_build/dev/lib/bandit/ebin/bandit.app")) == "built"
    refute File.exists?(Path.join(ctx.slot, "_build/dev/lib/todo_app"))
    refute File.exists?(Path.join(ctx.slot, "_build/test"))
  end

  @tag subject: "Lagrange.Hosting.Publish.Phases/sandbox-fr-253-s1-file-candidate"
  test "sandbox/FR-253/S1: a file the candidate already holds is kept", ctx do
    write(ctx.slot, "deps/bandit/mix.exs", "candidate")

    assert :ok = Phases.from_development(ctx.run)

    assert File.read!(Path.join(ctx.slot, "deps/bandit/mix.exs")) == "candidate"
  end

  @tag subject: [
         "Lagrange.Hosting.Publish.Phases/differing-lock-copies-nothing",
         "sandbox/FR-253/S2"
       ]
  test "a differing lock copies nothing", ctx do
    write(ctx.slot, "mix.lock", ~s(%{"bandit" => {:hex, :bandit, "1.13.1"}}))

    assert :ok = Phases.from_development(ctx.run)

    refute File.exists?(Path.join(ctx.slot, "deps"))
    refute File.exists?(Path.join(ctx.slot, "_build"))
  end

  defp write(root, path, body) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, body)
  end
end
