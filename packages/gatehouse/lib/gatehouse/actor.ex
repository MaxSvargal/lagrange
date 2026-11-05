defmodule Gatehouse.Actor do
  @moduledoc """
  Who is committing, from `GATEHOUSE_ACTOR` (`verification/FR-1003`):
  `agent` for an agent session's diff, `runner` for a loop's own commits,
  and a person when it is unset or holds any other value. A diff check
  refuses an agent and reports to anyone else, since a person edits
  contracts, task lists and read-only paths by design.
  """
  @moduledoc tier: :internal

  @type t :: :agent | :runner | :person

  @doc "The actor `GATEHOUSE_ACTOR` names."
  @spec current() :: t()
  def current, do: parse(System.get_env("GATEHOUSE_ACTOR"))

  @doc false
  @spec parse(String.t() | nil) :: t()
  def parse("agent"), do: :agent
  def parse("runner"), do: :runner
  def parse(_other), do: :person

  @doc """
  A diff check's step outcome: `:ok` with no finding, `{:error, text}` for
  an agent, else the findings printed and `{:warned, text}`.
  """
  @spec outcome(String.t(), [String.t()], t()) ::
          :ok | {:error, String.t()} | {:warned, String.t()}
  def outcome(_name, [], _actor), do: :ok

  def outcome(name, findings, :agent),
    do: {:error, "#{name}:\n" <> Enum.map_join(findings, "\n", &("  " <> &1))}

  def outcome(name, findings, _actor) do
    text = Enum.map_join(findings, "\n", &("  " <> &1))
    Mix.shell().info([:yellow, "#{name}: reported\n", text])
    {:warned, text}
  end
end
