defmodule Lagrange.Engine.Roles.Reask do
  @moduledoc """
  Ask again, a bounded number of times, when the reply could not be read.

  A model can end its turn one character short of a complete reply, on any
  role. That is work that did not arrive, not work that went wrong, so the
  role asks again instead of failing the run. This is the one loop; the bound
  is the caller's.

  ## What it does not do

  ⚠️ It re-asks; it does not repair. Closing the braces would invent where the
  model's text ends (see `Lagrange.Engine.Roles.Reply`).

  ⚠️ It is bounded, and the caller says by how much: the bound is a judgment
  about a particular reply's shape.

  ⚠️ What is worth asking again about is the caller's too: `again` answers
  `{:reask, prompt}` or `:settled`, so a role can retry an unreadable reply
  without retrying one it read and refused.

  ## The last attempt is not consulted

  `again` is called only while an attempt remains, so a role's log line ("asking
  once more") cannot be written by the attempt that will not ask again, and the
  value returned is always the last attempt's own outcome rather than something
  this module builds. A caller that wants to say something different about an
  exhausted bound says it about that outcome, where it knows what the bound was.
  """
  @moduledoc tier: :internal

  @typedoc "One attempt's outcome: whatever the caller's ask-and-read produced."
  @type outcome :: term()

  @doc """
  Runs `attempt` on `prompt`, up to `bound` times, while `again` asks for more.

  `attempt` is one full cycle -- call the model, read the reply -- and `again`
  reads its outcome and returns `{:reask, prompt}` to spend another attempt or
  `:settled` to stop. The return value is the last attempt's outcome, whether
  it settled or the bound ran out.
  """
  @spec bounded(String.t(), pos_integer(), (String.t() -> outcome()), (outcome() ->
                                                                         {:reask, String.t()}
                                                                         | :settled)) :: outcome()
  def bounded(prompt, bound, attempt, again)
      when is_binary(prompt) and is_integer(bound) and bound >= 1 and
             is_function(attempt, 1) and is_function(again, 1) do
    outcome = attempt.(prompt)

    with true <- bound > 1,
         {:reask, next} <- again.(outcome) do
      bounded(next, bound - 1, attempt, again)
    else
      _spent_or_settled -> outcome
    end
  end
end
