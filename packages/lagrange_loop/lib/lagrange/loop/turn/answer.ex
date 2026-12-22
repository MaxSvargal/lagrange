defmodule Lagrange.Loop.Turn.Answer do
  @moduledoc """
  The turn that delivers a person's answer to a parked run (`coding-loop/FR-250`):
  in the run's session, or after an overflow in a fresh one that continues
  from the closing note.
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  alias Lagrange.Loop.Prompt

  @impl true
  def name, do: :answer

  @impl true
  def prompt(_task, %{overflow: note, ctx: ctx, text: text, file: file}) do
    scr = if file, do: "Change request: `#{file}`\n", else: ""

    Prompt.continue(ctx, note) <>
      "\nA person answered your ask.\n#{scr}Answer:\n#{Prompt.person(text)}"
  end

  def prompt(_task, %{fixed: fixed, text: text, file: file}), do: Prompt.answer(fixed, text, file)
end
