defmodule MyApp.Summarize.Summarizer do
  @moduledoc "Asks the model for a one-sentence summary of the instruction."
  use Lagrange.Engine.Roles.Base, role: :summarizer

  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.OutputContract

  @prompt "Summarize the following in one sentence."

  @impl true
  def job, do: "summarize the instruction"

  @impl true
  def reads, do: ["objective"]

  @impl true
  def plan(input, _context), do: {:ok, %{"steps" => [], "objective" => objective(input)}}

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, context) do
    contract = OutputContract.new([{"summary", ~s("one sentence")}])

    form =
      OutputContract.form(
        contract,
        Context.locale(context),
        context.profiles,
        Context.reply(context)
      )

    prompt = Enum.join([@prompt, objective(input) || "", form], "\n\n")

    case Lagrange.Engine.Roles.Base.completion(context, :execute, prompt, contract) do
      {:ok, %{"summary" => summary}} -> {:ok, %{"summary" => summary}}
      {:unreadable, _reason, text} -> {:ok, %{"summary" => text}}
      other -> other
    end
  end

  @doc "The `:summary` artifact: the text the stage wrote."
  def summary(_run, stage), do: {:ok, %{"text" => (stage.output || %{})["summary"]}}
end
