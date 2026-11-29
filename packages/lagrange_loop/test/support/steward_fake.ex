defmodule Lagrange.Loop.Test.StewardFake do
  @moduledoc """
  A recording `Lagrange.Loop.Steward.Actions`: each call sends
  `{:steward, verb, trigger_id}` and `{:steward_root, verb, trigger_id, root}`,
  the root of the pass that called it, to `opts[:test]` and returns
  `opts[:replies][verb]`, a value or a function of the trigger, else a
  success naming the verb. `lacks/1` returns `opts[:lacks]`, else none.
  """

  @behaviour Lagrange.Loop.Steward.Actions

  @impl true
  def land(trigger, ctx), do: reply(:land, trigger, ctx)
  @impl true
  def rerun(trigger, ctx), do: reply(:rerun, trigger, ctx)
  @impl true
  def deploy(trigger, ctx), do: reply(:deploy, trigger, ctx)
  @impl true
  def approve(trigger, ctx), do: reply(:approve, trigger, ctx)
  @impl true
  def answer(trigger, text, ctx), do: reply({:answer, text}, trigger, ctx)
  @impl true
  def close(trigger, reason, ctx), do: reply({:close, reason}, trigger, ctx)
  @impl true
  def choose(trigger, _options, ctx), do: reply(:choose, trigger, ctx)
  @impl true
  def converge_check(trigger, ctx), do: reply(:converge_check, trigger, ctx)
  @impl true
  def converge(trigger, ctx), do: reply(:converge, trigger, ctx)

  @impl true
  def lacks(opts), do: opts[:lacks] || %{}

  defp reply(verb, trigger, ctx) do
    send(ctx.opts[:test], {:steward, verb, trigger["id"]})
    send(ctx.opts[:test], {:steward_root, verb, trigger["id"], ctx.root})
    name = if is_tuple(verb), do: elem(verb, 0), else: verb

    case get_in(ctx.opts, [:replies, name]) do
      nil -> {:ok, %{command: "fake #{name}", result: "#{name} done"}}
      fun when is_function(fun, 1) -> fun.(trigger)
      value -> value
    end
  end
end
