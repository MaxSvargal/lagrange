defmodule Gatehouse.Actor do
  @moduledoc """
  Who is committing, as `GATEHOUSE_ACTOR` names it (`verification/FR-1003`):
  `:agent` for an agent session's diff, `:runner` for a loop's own commits,
  and `:person` when it is unset or holds any other value.
  """
  @moduledoc tier: :public

  @type t :: :agent | :runner | :person

  @doc "The actor `GATEHOUSE_ACTOR` names in this process's environment."
  @spec current() :: t()
  def current do
    case System.get_env("GATEHOUSE_ACTOR") do
      "agent" -> :agent
      "runner" -> :runner
      _ -> :person
    end
  end
end
