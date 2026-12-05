# protects: testing/FR-1404 a suite deletes its caller's GATEHOUSE_ and LAGRANGE_LOOP_ variables before any test runs, keeping only the list of variables the gate hands its suites
defmodule Gatehouse.Tests.CallerEnvTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.CallerEnv

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 900_000

  # Fixed at compile time: the working directory is global and other async tests change it.
  @package Path.expand("../../..", __DIR__)

  # The modules that start a suite or hand one its environment.
  @runners [
    Gatehouse.Tests.Lanes,
    Gatehouse.Tests.Risk,
    Gatehouse.Tests.ReachReplay,
    Gatehouse.Mutation.Runner,
    Gatehouse.HeavyRun,
    Gatehouse.HeavyRun.Queue,
    Gatehouse.HeavyRun.Queue.Runner
  ]

  @prefix ~r/^(GATEHOUSE|LAGRANGE_LOOP)_[A-Z0-9_]+$/

  # Each gate or loop name the source puts into an environment: `{name, value}` with a value
  # that sets it, or `System.put_env(name, value)`, the name a literal or a module attribute.
  defp put_names(source) do
    ast = Code.string_to_quoted!(source)

    {_, attrs} =
      Macro.prewalk(ast, %{}, fn
        {:@, _, [{attr, _, [value]}]} = node, acc when is_binary(value) ->
          {node, Map.put(acc, attr, value)}

        node, acc ->
          {node, acc}
      end)

    {_, found} =
      Macro.prewalk(ast, MapSet.new(), fn
        {name, value} = node, acc when value not in [nil, false] ->
          {node, put(acc, literal(name, attrs))}

        {{:., _, [{:__aliases__, _, [:System]}, :put_env]}, _, [name, _value]} = node, acc ->
          {node, put(acc, literal(name, attrs))}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp literal(name, _attrs) when is_binary(name), do: name
  defp literal({:sigil_c, _, [{:<<>>, _, [name]}, _]}, _attrs), do: name
  defp literal({:@, _, [{attr, _, context}]}, attrs) when is_atom(context), do: attrs[attr]
  defp literal(_name, _attrs), do: nil

  defp put(acc, name) when is_binary(name),
    do: if(name =~ @prefix, do: MapSet.put(acc, name), else: acc)

  defp put(acc, _name), do: acc

  defp unlisted(sources) do
    sources
    |> Enum.flat_map(&Enum.to_list(put_names(&1)))
    |> Enum.uniq()
    |> Enum.reject(&(&1 in CallerEnv.kept()))
    |> Enum.sort()
  end

  defp source(module), do: module.module_info(:compile)[:source] |> to_string() |> File.read!()

  defp unrelated_commit(dir) do
    repo = Path.join(dir, "unrelated")
    File.mkdir_p!(repo)
    File.write!(Path.join(repo, "a.txt"), "a\n")
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    for args <- [~w(init -q -b main), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    {sha, 0} = git.(~w(rev-parse HEAD))
    String.trim(sha)
  end

  @tag scenario: "testing/FR-1404/S1"
  test "the caller's base reaches no test of gatehouse_run_test.exs", %{tmp_dir: dir} do
    {out, status} =
      System.cmd("mix", ["test", "test/mix/tasks/gatehouse_run_test.exs"],
        cd: @package,
        env:
          Gatehouse.Tests.ChildEnv.env([
            {"MIX_ENV", "test"},
            {"GATEHOUSE_BASE", unrelated_commit(dir)},
            {"GATEHOUSE_TEST_PASSES", nil}
          ]),
        stderr_to_stdout: true
      )

    assert status == 0, out
    assert out =~ ~r/Result: \d+ passed\n/, out
    refute out =~ "Failed:", out
  end

  @tag scenario: "testing/FR-1404/S2"
  test "attach keeps the gate's own variables and deletes the caller's", %{tmp_dir: dir} do
    script = Path.join(dir, "attach.exs")

    File.write!(script, """
    Gatehouse.Tests.Recorder.attach()
    IO.puts("passes=" <> inspect(System.get_env("GATEHOUSE_TEST_PASSES")))
    IO.puts("base=" <> inspect(System.get_env("GATEHOUSE_BASE")))
    IO.puts("loop=" <> inspect(System.get_env("LAGRANGE_LOOP_RUN")))
    """)

    File.write!(Path.join(dir, "run"), :erlang.term_to_binary(%{derived_skip: []}))

    pa =
      :code.get_path()
      |> Enum.map(&to_string/1)
      |> Enum.filter(&String.contains?(&1, "_build"))
      |> Enum.flat_map(&["-pa", &1])

    {out, 0} =
      System.cmd("elixir", pa ++ [script],
        env:
          Gatehouse.Tests.ChildEnv.env([
            {"GATEHOUSE_TEST_PASSES", Path.join(dir, "run")},
            {"GATEHOUSE_BASE", "origin/main"},
            {"LAGRANGE_LOOP_RUN", "1"}
          ]),
        stderr_to_stdout: true
      )

    assert out =~ ~s(passes="#{Path.join(dir, "run")}"), out
    assert out =~ "base=nil", out
    assert out =~ "loop=nil", out
  end

  @tag scenario: "testing/FR-1404/S3"
  test "every name the runners put into a suite's environment is kept" do
    assert unlisted(Enum.map(@runners, &source/1)) == []

    fixture = """
    defmodule Fixture do
      def env(run), do: [{"GATEHOUSE_NEW_KNOB", run}, {"GATEHOUSE_ACTOR", nil}]
    end
    """

    assert unlisted([fixture | Enum.map(@runners, &source/1)]) == ["GATEHOUSE_NEW_KNOB"]
  end

  test "clear deletes by prefix and keeps the list" do
    assert "GATEHOUSE_TEST_PASSES" in CallerEnv.kept()
    refute "GATEHOUSE_BASE" in CallerEnv.kept()
    refute Enum.any?(CallerEnv.kept(), &String.starts_with?(&1, "LAGRANGE_PREPUSH"))
  end
end
