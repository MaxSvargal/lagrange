defmodule Ops.Gates.SourceRules.ChildRunEnv do
  @moduledoc """
  A test that starts a child `mix` or `elixir` through `System.cmd/3` gives
  it `env: Gatehouse.Tests.ChildEnv.env(...)`, written in the call. Without
  it the child inherits the parent's `LAGRANGE_GATE`,
  `LAGRANGE_TEST_KIT_MOUNT`, `GATEHOUSE_TEST_PASSES` and `MIX_TEST_PARTITION`:
  under a gate lane it deselects its own resources, mounts nothing or writes
  over the parent's passes.

  What counts: a call `System.cmd(command, args)` or `System.cmd(command,
  args, opts)` in a file under a package's or ops' `test/`, whose command is
  the literal `"mix"` or `"elixir"` or `System.find_executable/1` of one. It
  passes when `opts` holds `env:` whose value is a call of `env/0` or `env/1`
  on a module named `ChildEnv`. A file the `child_run_env` seam lists holds
  such calls from before the rule; a listed file with none left is named, so
  its row goes.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules, only: [rule: 2, files: 2]
  import Ops.Gates.SourceRules, only: [seam: 1]

  @rule "child_run_env"
  @globs ["packages/*/test/**/*.{ex,exs}", "ops/test/**/*.{ex,exs}"]
  @commands ["mix", "elixir"]

  @impl true
  def rules, do: [rule(@rule, &check/1)]

  defp check(root) do
    permitted = Map.new(seam(@rule), &row/1)

    for rel <- files(root, @globs),
        lines = bare(File.read!(Path.join(root, rel))),
        finding <- findings(rel, lines, Map.has_key?(permitted, rel)),
        do: finding
  end

  defp row({file, _reason}), do: {file, true}
  defp row(file), do: {file, true}

  defp findings(rel, lines, false) do
    for line <- lines,
        do: %{
          file: rel,
          line: line,
          message:
            "starts a child `mix` or `elixir` without `env: Gatehouse.Tests.ChildEnv.env(...)`; " <>
              "it would inherit the parent's gate variables"
        }
  end

  defp findings(_rel, [_ | _], true), do: []

  defp findings(rel, [], true),
    do: [
      %{
        file: rel,
        line: 1,
        message:
          "holds no bare child `mix` or `elixir` run any more; drop its `#{@rule}` seam row"
      }
    ]

  # The lines of the calls that start a child without the helper's env.
  defp bare(source) do
    case Code.string_to_quoted(source, columns: false) do
      {:ok, ast} ->
        {_ast, lines} =
          Macro.prewalk(ast, [], fn
            {{:., _, [{:__aliases__, _, [:System]}, :cmd]}, meta, [command, _args | opts]} = node,
            lines ->
              if child?(command) and not helped?(opts),
                do: {node, [meta[:line] | lines]},
                else: {node, lines}

            node, lines ->
              {node, lines}
          end)

        Enum.reverse(lines)

      {:error, _error} ->
        []
    end
  end

  defp child?(command) when command in @commands, do: true

  defp child?({{:., _, [{:__aliases__, _, [:System]}, :find_executable]}, _, [command]}),
    do: command in @commands

  defp child?(_command), do: false

  defp helped?([opts]) when is_list(opts) do
    case Keyword.keyword?(opts) && Keyword.get(opts, :env) do
      {{:., _, [{:__aliases__, _, alias}, :env]}, _, args} when length(args) <= 1 ->
        List.last(alias) == :ChildEnv

      _other ->
        false
    end
  end

  defp helped?(_opts), do: false
end
