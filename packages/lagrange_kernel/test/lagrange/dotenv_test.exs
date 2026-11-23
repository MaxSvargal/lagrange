defmodule Lagrange.DotenvTest do
  @moduledoc "The development variables-file loader a product's `config.exs` imports (`platform/FR-227`, `platform/FR-337`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @dotenv Path.expand("../../priv/config/dotenv.exs", __DIR__)
  @loader Path.expand("../../lib/lagrange/dotenv.ex", __DIR__)
  @key "LAGRANGE_AI_ANTHROPIC_KEY"
  @env_file "." <> "env"

  @tag scenario: "platform/FR-227/S1"
  @tag subject: "platform/FR-227/S1/a-worktree-reads-the-main-checkout-file"
  test "a worktree without its own variables file reads the main checkout's", %{tmp_dir: tmp} do
    worktree = checkout(tmp, "from-main")
    assert read(worktree, :dev, nil) == "from-main"
  end

  @tag subject: "platform/FR-227/S1/a-set-variable-wins"
  test "a variable already set wins, a worktree's own file comes first, and prod reads nothing",
       %{tmp_dir: tmp} do
    worktree = checkout(tmp, "from-main")
    assert read(worktree, :dev, "exported") == "exported"
    assert read(worktree, :prod, nil) == ""

    File.write!(Path.join([worktree, "../..", @env_file]), "export #{@key}='own'\n")
    assert read(worktree, :dev, nil) == "own"
  end

  @tag scenario: "platform/FR-337/S1"
  @tag subject: "platform/FR-337/S1/a-test-run-does-not-see-the-env-file"
  test "a test run reads no variable from the file and keeps a shell-set one", %{tmp_dir: tmp} do
    worktree = checkout(tmp, "from-main")
    assert read(worktree, :test, nil) == ""
    assert read(worktree, :test, "exported") == "exported"
  end

  @tag scenario: "platform/FR-337/S2"
  @tag subject: "platform/FR-337/S2/a-live-run-loads-the-file-itself"
  test "the loader sets the file's variables and keeps a set one", %{tmp_dir: tmp} do
    worktree = checkout(tmp, "from-main")
    assert load(worktree, nil) == "from-main"
    assert load(worktree, "exported") == "exported"
  end

  defp checkout(tmp, value) do
    main = Path.join(tmp, "main")
    worktree = Path.join([main, "trees", "wt", "apps", "one"])
    gitdir = Path.join([main, ".git", "worktrees", "wt"])
    File.mkdir_p!(gitdir)
    File.mkdir_p!(worktree)
    File.write!(Path.join(main, @env_file), "# comment\n\n#{@key}=\"#{value}\"\n")
    File.write!(Path.join([main, "trees", "wt", ".git"]), "gitdir: #{gitdir}\n")
    worktree
  end

  defp load(dir, set) do
    script =
      "Code.require_file(#{inspect(@loader)}); Lagrange.Dotenv.load(); " <>
        "IO.write(System.get_env(#{inspect(@key)}, \"\"))"

    {out, 0} =
      System.cmd("elixir", ["-e", script], cd: dir, env: [{@key, set}], stderr_to_stdout: true)

    out
  end

  defp read(dir, env, set) do
    script =
      "Config.Reader.read!(#{inspect(@dotenv)}, env: #{inspect(env)}); " <>
        "IO.write(System.get_env(#{inspect(@key)}, \"\"))"

    {out, 0} =
      System.cmd("elixir", ["-e", script], cd: dir, env: [{@key, set}], stderr_to_stdout: true)

    out
  end
end
