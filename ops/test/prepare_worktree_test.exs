defmodule Ops.PrepareWorktreeTest do
  @moduledoc "A gate run in a linked worktree with no `deps/` prepares it before the root project loads (`testing/FR-1068`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../..", __DIR__)
  @script Path.join(@root, "ops/scripts/prepare_deps.exs")

  defp linked_worktree(root, files) do
    main = Path.join(root, "main")

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(main, path)))
      File.write!(Path.join(main, path), text)
    end

    git = &System.cmd("git", &1, cd: main, stderr_to_stdout: true)
    {_, 0} = git.(["init", "-q"])
    {_, 0} = git.(["add", "."])
    {_, 0} = git.(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "x"])
    {_, 0} = git.(["worktree", "add", "-q", Path.join(root, "wt")])
    {main, Path.join(root, "wt")}
  end

  # The first entry of each alias row the root `mix.exs` names in `rows`.
  defp first_entries(rows) do
    {_, found} =
      @root
      |> Path.join("mix.exs")
      |> File.read!()
      |> Code.string_to_quoted!()
      |> Macro.prewalk(%{}, fn
        {row, [first | _]} = node, acc when is_atom(row) ->
          if row in rows, do: {node, Map.put(acc, row, Macro.to_string(first))}, else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found
  end

  @tag scenario: "testing/FR-1068/S1"
  @tag timeout: 300_000
  test "mix precommit in a fresh worktree with no deps brings deps to the lock and reaches its first step",
       %{tmp_dir: tmp} do
    [entry] =
      @root
      |> Path.join("mix.lock")
      |> File.read!()
      |> String.split("\n")
      |> Enum.filter(&String.starts_with?(&1, ~s(  "elixir_make":)))

    [_, version] = Regex.run(~r/:elixir_make, "([^"]+)"/, entry)

    mix = """
    Code.require_file(#{inspect(@script)})

    defmodule FreshWorktree.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :fresh_worktree,
          version: "0.1.0",
          deps: [{:elixir_make, "#{version}"}],
          aliases: [precommit: [&prepare_deps/1, "deps.loadpaths", &first_step/1]]
        ]

      defp prepare_deps(_args), do: Ops.PrepareDeps.run(__DIR__)
      defp first_step(_args), do: File.write!("first_step.ran", "")
    end
    """

    {main, wt} =
      linked_worktree(tmp, %{
        "mix.exs" => mix,
        "mix.lock" => "%{\n" <> entry <> "\n}\n",
        ".gitignore" => "deps/\n_build/\n"
      })

    File.mkdir_p!(Path.join(main, "deps"))

    {_, 0} =
      System.cmd("cp", ["-R", Path.join(@root, "deps/elixir_make"), Path.join(main, "deps/")])

    refute File.exists?(Path.join(wt, "deps"))

    env =
      [{"HEX_OFFLINE", "1"}] ++
        for name <- ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS),
            do: {name, nil}

    {output, status} =
      System.cmd("mix", ["precommit"],
        cd: wt,
        env: Gatehouse.Tests.ChildEnv.env(env),
        stderr_to_stdout: true
      )

    refute output =~ "Unchecked dependencies"
    assert status == 0, output
    assert File.regular?(Path.join(wt, "deps/elixir_make/mix.exs"))
    assert File.exists?(Path.join(wt, "first_step.ran"))

    assert first_entries([:precommit, :prepush]) ==
             %{precommit: "&prepare_deps/1", prepush: "&prepare_deps/1"}

    assert File.read!(Path.join(@root, "mix.exs")) =~
             "for({name, step} <- Gatehouse.StepAlias.aliases(), do: {name, [&prepare_deps/1, step]})"
  end
end
