defmodule Lagrange.Engine.Prompt.Shipped do
  @moduledoc """
  Loads the shipped templates of `Lagrange.Engine.Prompt.Fragment`'s subjects
  when it compiles (`agents/FR-294`): a subject with no template, one whose
  calls differ from its declaration, or a call that reads a variable it does
  not declare fails the build.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Prompt.Template

  @doc """
  Each subject's texts by call, and each `{subject, call}`'s parsed
  template, read from `dir/<subject>.md`. Raises `CompileError` naming what
  is missing or wrong.
  """
  @spec load!(Path.t(), %{String.t() => %{String.t() => [atom()]}}) ::
          {%{String.t() => %{String.t() => String.t()}},
           %{{String.t(), String.t()} => Template.t()}}
  def load!(dir, declared) do
    shipped = Map.new(declared, fn {subject, calls} -> {subject, texts!(dir, subject, calls)} end)

    templates =
      for {subject, texts} <- shipped, {call, text} <- texts, into: %{} do
        {{subject, call}, template!(dir, subject, call, text, declared[subject][call])}
      end

    {shipped, templates}
  end

  defp texts!(dir, subject, calls) do
    path = Path.join(dir, subject <> ".md")

    unless File.exists?(path),
      do:
        raise(CompileError,
          description: "the prompt subject #{subject} has no shipped template at #{path}"
        )

    texts = path |> File.read!() |> Template.split_calls()

    if Enum.sort(Map.keys(texts)) != Enum.sort(Map.keys(calls)),
      do:
        raise(CompileError,
          file: path,
          description:
            "holds the calls #{inspect(Map.keys(texts))}, not #{inspect(Map.keys(calls))}"
        )

    texts
  end

  defp template!(dir, subject, call, text, variables) do
    template = Template.parse!(text, "#{subject} #{call}")

    case Template.undeclared(template, variables) do
      [] ->
        template

      undeclared ->
        raise CompileError,
          file: Path.join(dir, subject <> ".md"),
          description: "#{call} uses #{inspect(undeclared)}, which it does not declare"
    end
  end
end
