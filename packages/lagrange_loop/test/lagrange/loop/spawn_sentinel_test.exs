defmodule Lagrange.Loop.SpawnSentinelTest do
  @moduledoc "No runtime or git variable of the loop's own process reaches a child it starts (`coding-loop/FR-10390`)."
  # protects: coding-loop/FR-10390
  # guards: the real entry points with no :cmd stub, real child processes, a real git repo; a `mix`, `git` and agent CLI first on PATH dump the env each child saw. PATH and the poisoned env are global, so not async.
  use ExUnit.Case, async: false

  alias Lagrange.Loop.{Gate, MainStatic, TaskGate, Worktree}
  alias Lagrange.Loop.Agent.Cli

  @moduletag :tmp_dir

  @poison %{
    "MIX_BUILD_ROOT" => "/sentinel/build-root",
    "MIX_BUILD_PATH" => "/sentinel/build-path",
    "MIX_DEPS_PATH" => "/sentinel/deps",
    "LAGRANGE_PATH" => "/sentinel/lagrange",
    "GIT_DIR" => "/sentinel/git-dir",
    "GIT_WORK_TREE" => "/sentinel/work-tree",
    "GIT_INDEX_FILE" => "/sentinel/index",
    "GATEHOUSE_ACTOR" => "runner"
  }

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp repo!(dir) do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    git!(repo, ["init", "-q", "-b", "main"])
    File.write!(Path.join(repo, "mix.exs"), "")
    git!(repo, ["add", "."])
    git!(repo, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "init"])
    {tip, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: repo)
    {repo, String.trim(tip)}
  end

  defp fakes!(dir) do
    bin = Path.join(dir, "bin")
    dumps = Path.join(dir, "dumps")
    File.mkdir_p!(bin)
    File.mkdir_p!(dumps)
    label = Path.join(dir, "label")
    dump = "{ env; echo ARGV=\"$*\"; } > \"#{dumps}/$(cat '#{label}')-$(basename \"$0\")-$$\""

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    #{dump}
    [ "$1" = gatehouse.step ] && printf '{"step":"%s","status":"passed","findings":[]}\\n' "$2"
    exit 0
    """)

    File.write!(Path.join(bin, "git"), """
    #!/bin/sh
    #{dump}
    exec '#{System.find_executable("git")}' "$@"
    """)

    File.write!(Path.join(bin, "agent-cli"), """
    #!/bin/sh
    if [ "$1" = auth ]; then echo '{"loggedIn":true}'; exit 0; fi
    #{dump}
    cat > /dev/null
    echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
    """)

    for f <- ~w(mix git agent-cli), do: File.chmod!(Path.join(bin, f), 0o755)
    {bin, dumps, label}
  end

  defp poison!(bin) do
    keys = ["PATH" | Map.keys(@poison)]
    before = Map.new(keys, &{&1, System.get_env(&1)})
    System.put_env(Map.put(@poison, "PATH", bin <> ":" <> System.get_env("PATH")))

    on_exit(fn ->
      for {k, v} <- before, do: if(v, do: System.put_env(k, v), else: System.delete_env(k))
    end)
  end

  defp seen(dumps) do
    for file <- File.ls!(dumps), into: %{} do
      env =
        dumps
        |> Path.join(file)
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Map.new(&List.to_tuple(String.split(&1, "=", parts: 2)))

      {file, env}
    end
  end

  @tag scenario: "coding-loop/FR-10390/S5"
  test "guards, Gate.check, main-static, prepare and the agent CLI start children free of the parent sentinels",
       %{tmp_dir: dir} do
    {repo, tip} = repo!(dir)
    {bin, dumps, label} = fakes!(dir)
    poison!(bin)

    drive = fn name, fun ->
      File.write!(label, name)
      fun.()
    end

    drive.("guards", fn -> TaskGate.guards(repo, env: []) end)
    drive.("gate", fn -> Gate.check(repo, "precommit", "main", seats: 1, cpus: 1) end)
    drive.("static", fn -> MainStatic.check(repo, tip) end)
    drive.("prepare", fn -> Worktree.prepare(repo) end)

    drive.("cli", fn ->
      request = %{
        prompt: "p",
        system: "s",
        settings: "{}",
        cwd: repo,
        model: [model: "haiku"],
        resume: nil,
        schema: %{},
        env: [],
        on_call: fn _, _ -> :cont end
      }

      Cli.turn(request, executable: Path.join(bin, "agent-cli"), home: dir, seats: 1, cpus: 1)
    end)

    seen = seen(dumps)

    for name <- ~w(guards gate static prepare cli),
        do:
          assert(
            Enum.any?(Map.keys(seen), &String.starts_with?(&1, name <> "-")),
            "no child of #{name}"
          )

    assert Enum.any?(Map.keys(seen), &String.starts_with?(&1, "static-git-"))

    leaks =
      for {file, env} <- seen,
          {key, value} <- @poison,
          key != "GATEHOUSE_ACTOR",
          env[key] == value,
          do: {file, key}

    assert leaks == []
    inspect(for {f, e} <- seen, String.starts_with?(f, "gate-"), do: {f, e["ARGV"]})

    for {file, env} <- seen,
        String.starts_with?(file, "cli-agent-cli") or
          (String.starts_with?(file, ["guards-mix", "gate-mix"]) and
             env["ARGV"] =~ ~r/^gatehouse\.(run|step) /),
        do: assert({file, env["GATEHOUSE_ACTOR"]} == {file, "agent"})
  end
end
