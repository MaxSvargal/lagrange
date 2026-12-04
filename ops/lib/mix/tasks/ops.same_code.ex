defmodule Mix.Tasks.Ops.SameCode do
  @shortdoc "Fails when a changed file's code differs from its code at REF"

  @moduledoc """
  Fail when an `.ex` or `.exs` file changed since `REF` under the paths parses
  at `REF` and in the tree to different code, with metadata and the text of
  `@moduledoc`, `@doc`, `@typedoc` and `@shortdoc` set aside, so a trim of
  comments and docs passes. From the repository root:

      mix ops.same_code REF PATH...
  """
  use Mix.Task

  @docs [:moduledoc, :doc, :typedoc, :shortdoc]

  @impl Mix.Task
  def run([ref | paths]) do
    {changed, 0} =
      System.cmd("git", ["diff", "--name-only", "--relative", ref, "--" | paths])

    differing =
      for file <- String.split(changed, "\n", trim: true),
          Path.extname(file) in [".ex", ".exs"],
          File.regular?(file),
          {:ok, old} <- [show(ref, file)],
          {:ok, old} <- [code(old)],
          {:ok, new} <- [code(File.read!(file))],
          old != new,
          do: file

    case differing do
      [] -> Mix.shell().info("same_code: no changed file differs in code from #{ref}")
      files -> Mix.raise("same_code: code differs from #{ref} in\n  " <> Enum.join(files, "\n  "))
    end
  end

  defp show(ref, file) do
    case System.cmd("git", ["show", "#{ref}:./#{file}"], stderr_to_stdout: true) do
      {text, 0} -> {:ok, text}
      _missing -> :error
    end
  end

  defp code(text) do
    case Code.string_to_quoted(text, columns: false) do
      {:ok, ast} -> {:ok, Macro.prewalk(ast, &normalize/1)}
      {:error, _} -> :error
    end
  end

  defp normalize({:@, _, [{name, _, [text]}]}) when name in @docs and not is_list(text) do
    if is_atom(text),
      do: {:@, [], [{name, [], [text]}]},
      else: {:@, [], [{name, [], [:text]}]}
  end

  defp normalize({form, meta, args}) when is_list(meta), do: {form, [], args}
  defp normalize(other), do: other
end
