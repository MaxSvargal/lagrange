defmodule Axonn.Engine.Prompt.Fragments do
  @moduledoc """
  Prompt subjects a product ships from its own directory (`platform/FR-038`):
  `use Axonn.Engine.Prompt.Fragments, dir: ..., declared: %{subject => calls}`
  loads `dir/<subject>.md` with `Axonn.Engine.Prompt.Shipped.load!/2` when
  the product compiles. A pipeline names the module in its `prompt`
  section's `fragments`, and `Axonn.Engine.Prompt.Fragment` serves its
  subjects beside the engine's own.
  """

  alias Axonn.Engine.Prompt.Shipped
  alias Axonn.Engine.Prompt.Template

  @type entry :: %{
          calls: %{String.t() => [atom()]},
          shipped: %{String.t() => String.t()},
          templates: %{String.t() => Template.t()}
        }

  @doc "Each subject this module ships, with its calls, texts and parsed templates."
  @callback fragments() :: %{String.t() => entry()}

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @behaviour Axonn.Engine.Prompt.Fragments

      dir = Keyword.fetch!(opts, :dir)
      declared = Keyword.fetch!(opts, :declared)

      for subject <- Map.keys(declared), do: @external_resource(Path.join(dir, subject <> ".md"))

      @axonn_prompt_fragments Axonn.Engine.Prompt.Fragments.build!(dir, declared)

      @impl Axonn.Engine.Prompt.Fragments
      def fragments, do: @axonn_prompt_fragments
    end
  end

  @doc "The entries of `declared`, loaded from `dir`. Raises `CompileError` as `Shipped.load!/2` does."
  @spec build!(Path.t(), %{String.t() => %{String.t() => [atom()]}}) :: %{String.t() => entry()}
  def build!(dir, declared) do
    {shipped, templates} = Shipped.load!(dir, declared)

    Map.new(declared, fn {subject, calls} ->
      {subject,
       %{
         calls: calls,
         shipped: Map.fetch!(shipped, subject),
         templates: Map.new(Map.keys(calls), &{&1, Map.fetch!(templates, {subject, &1})})
       }}
    end)
  end
end
