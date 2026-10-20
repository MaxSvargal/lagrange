defmodule Ops.TestPutEnv do
  @moduledoc """
  The `Application.put_env` calls in test files (`testing/FR-039`), each
  named with its file, its line and the `config:` tag that replaces it.
  Reads source. Not compiled into any application: `Ops.Gates` and the
  graders load it with `Code.require_file/2`.
  """

  @root Path.expand("../..", __DIR__)
  @tests ["apps/*/test/**/*_test.exs", "packages/*/test/**/*_test.exs", "sdk/*/test/**/*_test.exs"]

  @type finding :: %{file: String.t(), line: pos_integer(), detail: String.t()}

  @doc "Each `Application.put_env` call in `files`."
  @spec findings([Path.t()]) :: [finding()]
  def findings(files) do
    for file <- files,
        text = File.read!(file),
        String.contains?(text, "put_env"),
        {:ok, ast} <- [Code.string_to_quoted(text, file: file, columns: false)],
        {line, args} <- calls(ast),
        do: %{file: file, line: line, detail: detail(args)}
  end

  @doc "The `*_test.exs` files under `root`."
  @spec test_files(Path.t()) :: [Path.t()]
  def test_files(root \\ @root) do
    @tests
    |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "The report lines for `argv`'s files, or for every test file when it is empty."
  @spec main([String.t()]) :: [String.t()]
  def main(argv) do
    files = if argv == [], do: test_files(), else: Enum.map(argv, &Path.expand(&1, @root))

    for finding <- files |> Enum.filter(&File.exists?/1) |> findings(),
        do: "  #{Path.relative_to(finding.file, @root)}:#{finding.line} #{finding.detail}"
  end

  defp calls(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [:Application]}, :put_env]}, meta, args} = node, acc ->
          {node, [{meta[:line], args} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp detail([app, key | _]) when is_atom(app) and is_atom(key) do
    "calls Application.put_env; declare it as `@tag config: [#{app}: [#{key}: ...]]` " <>
      "(read through Axonn.Config), or with_config/2 for a value built in the test"
  end

  defp detail(_args) do
    "calls Application.put_env; declare it as a `config:` tag " <>
      "(read through Axonn.Config), or with_config/2 for a value built in the test"
  end
end
