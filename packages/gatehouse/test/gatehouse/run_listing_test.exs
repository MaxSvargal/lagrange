defmodule Gatehouse.RunListingTest do
  # protects: one gate run lists the repository with one `git ls-files` and runs
  # each diff once, and every scanner still finds what it found when each base
  # directory listed itself (`testing/FR-1055`).
  use ExUnit.Case, async: true

  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Runs in a VM of its own, so the counting `git` first on its PATH sees
  # every git process the four steps start in one `Gatehouse.Gates.run/1`.
  @script ~S"""
  defmodule Fixture.Rows do
    def rules do
      for name <- [:nap, :doze],
          do: %{name: name, trees: :tests, instead: "Kit.wait/1", hint: "h", anchor: "a"}
    end

    def findings(source, names \\ [:nap, :doze]) do
      for {text, n} <- source |> String.split("\n") |> Enum.with_index(1),
          name <- names,
          text =~ "#{name}(",
          do: %{rule: name, line: n}
    end

    def added_lines(_diff), do: %{}
  end

  defmodule Fixture.Rules do
    @behaviour Gatehouse.SourceRules
    import Gatehouse.SourceRules

    def rules do
      [
        rule("tree", fn root -> found(files(root, "packages/**/*.ex")) end),
        rule("each", fn root ->
          found(Enum.flat_map(~w(a b c), &files(root, "packages/#{&1}/lib/**/*.ex")))
        end),
        rule("nested", fn root -> found(files(root, "packages/a/vendor/nested/**/*.ex")) end)
      ]
    end

    defp found(files), do: for(file <- files, do: %{file: file, line: 1, message: "listed"})
  end

  Mix.start()
  root = File.cwd!()
  parent = self()

  step = fn name, fun ->
    %Gatehouse.Step{
      name: name,
      fix: {:edit, "x"},
      run: fn _argv -> send(parent, {name, fun.()}) && :ok end
    }
  end

  rules = [Fixture.Rules, Gatehouse.SourceRules.TestHygiene]
  consumers = for p <- ~w(a b c), do: Path.join(root, "packages/#{p}/lib")

  steps = [
    step.("source_rules", fn -> Gatehouse.SourceRules.findings(rules, root, config_root: root) end),
    step.("registries", fn -> Gatehouse.Registries.check(root) end),
    step.("dead_paths", fn -> Enum.map(Gatehouse.DeadPaths.findings(root), & &1.message) end),
    step.("package_surface", fn ->
      Gatehouse.PackageSurface.uses(consumers) |> Map.get(:names) |> Enum.sort()
    end)
  ]

  for result <- Gatehouse.Gates.run(steps), do: result.status == :ok || raise(inspect(result))

  for {name, _} <- steps |> Enum.map(&{&1.name, nil}) do
    receive do
      {^name, value} -> IO.puts("RESULT " <> Base.encode64(:erlang.term_to_binary(value)))
    end
  end
  """

  defp fixture(dir, nested?) do
    repo = Path.join(dir, "repo")

    GitFixture.put!(repo, ".gatehouse.exs", """
    [
      source_rules: [
        tests: "packages/*/test/**/*.exs",
        hygiene: [rows: Fixture.Rows, practices: "doc.md", since: "a-change"]
      ],
      tests: [sources: "packages/a/lib/**/*.ex", tests: "packages/b/**/ignored.ex"]
    ]
    """)

    GitFixture.put!(repo, ".gitignore", "ignored.ex\n")
    GitFixture.put!(repo, "doc.md", "# Practices\n")

    for p <- ~w(a b c) do
      module = String.upcase(p)

      GitFixture.put!(
        repo,
        "packages/#{p}/lib/tracked.ex",
        "defmodule #{module}.T, do: def(t, do: 1)\n"
      )

      GitFixture.put!(repo, "packages/#{p}/lib/ignored.ex", "defmodule #{module}.I, do: nil\n")
      GitFixture.put!(repo, "packages/#{p}/test/#{p}_test.exs", "nap(1)\n")
    end

    GitFixture.repo!(repo, %{})

    for p <- ~w(a b c) do
      GitFixture.put!(
        repo,
        "packages/#{p}/lib/untracked.ex",
        "defmodule #{String.upcase(p)}.U, do: #{String.upcase(p)}.T.t()\n"
      )

      GitFixture.put!(repo, "packages/#{p}/test/#{p}_test.exs", "nap(1)\ndoze(2)\n")
    end

    if nested? do
      nested = Path.join(repo, "packages/a/vendor/nested")
      File.mkdir_p!(nested)
      GitFixture.repo!(nested, %{"lib/n.ex" => "defmodule N, do: nil\n"})
    end

    repo
  end

  # The four steps in one run of a child VM: `{results, git calls}`, each call
  # `{dir, args}`.
  defp run(dir, repo) do
    bin = Path.join(dir, "bin")
    log = Path.join(dir, "git.log")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "git"), """
    #!/bin/sh
    printf '%s\\t%s\\n' "$PWD" "$*" >> "#{log}"
    exec #{System.find_executable("git")} "$@"
    """)

    File.chmod!(Path.join(bin, "git"), 0o755)
    script = Path.join(dir, "run.exs")
    File.write!(script, @script)

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]

    {out, status} =
      System.cmd("elixir", paths ++ [script], cd: repo, env: env, stderr_to_stdout: true)

    assert status == 0, out

    results =
      for "RESULT " <> encoded <- String.split(out, "\n"),
          do: encoded |> Base.decode64!() |> :erlang.binary_to_term()

    calls =
      for line <- log |> File.read!() |> String.split("\n", trim: true),
          [cwd, args] = String.split(line, "\t", parts: 2),
          do: {Path.relative_to(cwd, repo), args}

    {results, calls}
  end

  defp listings(calls), do: Enum.filter(calls, fn {_dir, args} -> args =~ ~r/^ls-files -z/ end)

  defp by_rule(found, rule),
    do: for(%{rule: ^rule, file: file} <- found, do: file)

  describe "testing/FR-1055/S1" do
    @tag scenario: "testing/FR-1055/S1"
    test "testing/FR-1055/S1 one listing for every scanner, and the findings of a listing per directory",
         %{tmp_dir: dir} do
      repo = fixture(dir, false)
      {[source_rules, registries, dead_paths, uses], calls} = run(dir, repo)

      listed = for p <- ~w(a b c), f <- ~w(tracked untracked), do: "packages/#{p}/lib/#{f}.ex"
      assert by_rule(source_rules, "tree") == Enum.sort(listed)
      assert by_rule(source_rules, "each") == listed
      assert by_rule(source_rules, "nested") == []

      assert for(%{rule: "hygiene_ceiling", message: m} <- source_rules, do: m) == [
               "hygiene_doze 1 > 0; a new hit raises it, `mix fix` lowers it",
               "hygiene_nap 1 > 0; a new hit raises it, `mix fix` lowers it",
               "hygiene_doze 1 > 0; a new hit raises it, `mix fix` lowers it",
               "hygiene_nap 1 > 0; a new hit raises it, `mix fix` lowers it",
               "hygiene_doze 1 > 0; a new hit raises it, `mix fix` lowers it",
               "hygiene_nap 1 > 0; a new hit raises it, `mix fix` lowers it"
             ]

      assert registries == {[], []}

      assert dead_paths == [
               "tests.tests names `packages/b/**/ignored.ex`, which matches nothing; fix the entry or remove it"
             ]

      assert uses == [:., :__aliases__, :def, :defmodule, :do]

      assert [{".", _listing}] = listings(calls)
      repeated = calls |> Enum.frequencies() |> Enum.filter(fn {_call, n} -> n > 1 end)

      assert repeated == [],
             "git ran more than once with the same arguments: #{inspect(repeated)}"
    end
  end

  describe "testing/FR-1055/S2" do
    @tag scenario: "testing/FR-1055/S2"
    test "testing/FR-1055/S2 the files of a nested repository are listed by that repository",
         %{tmp_dir: dir} do
      repo = fixture(dir, true)
      {[source_rules | _], calls} = run(dir, repo)

      assert by_rule(source_rules, "nested") == ["packages/a/vendor/nested/lib/n.ex"]
      refute "packages/a/vendor/nested/lib/n.ex" in by_rule(source_rules, "tree")

      assert [{".", _}, {"packages/a/vendor/nested", _}] = Enum.sort(listings(calls))
    end
  end
end
