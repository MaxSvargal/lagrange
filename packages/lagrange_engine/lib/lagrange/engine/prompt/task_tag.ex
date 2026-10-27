defmodule Lagrange.Engine.Prompt.TaskTag do
  @moduledoc """
  `{% task %}...{% endtask %}`: the task layer of a call (`agents/FR-279`,
  layer 4), placed by the method that words it.

  The block's words are the role's, and the objective and constraints inside
  it are the run's. It renders its body between `Lagrange.Engine.Prompt`'s task
  markers, so the message can be told, on a session that already holds the
  task, that it stands, instead of being sent it again.
  """
  @moduledoc tier: :internal

  alias Solid.Parser

  @behaviour Solid.Tag

  @enforce_keys [:loc, :body]
  defstruct [:loc, :body]

  @impl true
  def parse("task", loc, context) do
    with {:ok, [{:end, _}], context} <- Solid.Lexer.tokenize_tag_end(context),
         {:ok, body, _tag, _tokens, context} <-
           Parser.parse_until(context, "endtask", "Expected endtask") do
      {:ok, %__MODULE__{loc: loc, body: body}, context}
    else
      {:ok, tokens, _context} ->
        {:error, "The task tag takes no argument", Parser.meta_head(tokens)}

      error ->
        error
    end
  end

  defimpl Solid.Renderable do
    def render(tag, context, options) do
      {body, context} = Solid.render(tag.body, context, options)
      {Lagrange.Engine.Prompt.Markers.task(IO.iodata_to_binary(body)), context}
    end
  end

  defimpl Solid.Block do
    def blank?(_tag), do: false
  end
end
