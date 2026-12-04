defmodule Lagrange.Operators.Permissions do
  @moduledoc """
  Every permission flag an operator can hold, with the actions that grant
  and revoke it (`operators/FR-012`). The admin's permissions panel renders
  this list.
  """
  @moduledoc tier: :extension

  alias Lagrange.Operators
  alias Lagrange.Operators.Operator

  @type permission :: %{
          flag: atom(),
          label: String.t(),
          description: String.t(),
          grant: atom(),
          revoke: atom()
        }

  @permissions [
    %{
      flag: :configures_agents?,
      label: "Configures agents",
      description:
        "Publishes agent profiles, prompts, tier bindings, plan caps, " <>
          "experiments and replays.",
      grant: :grant_agent_configuration,
      revoke: :revoke_agent_configuration
    }
  ]

  @doc "Every permission, in display order."
  @spec all() :: [permission()]
  def all, do: @permissions

  @doc "The permission whose flag is named `name`, or `nil`."
  @spec fetch(String.t() | atom()) :: permission() | nil
  def fetch(name), do: Enum.find(@permissions, &(to_string(&1.flag) == to_string(name)))

  @doc "Whether `operator` holds `permission`."
  @spec held?(Operator.t() | term(), permission()) :: boolean()
  def held?(%Operator{} = operator, %{flag: flag}), do: Map.get(operator, flag) == true
  def held?(_other, _permission), do: false

  @doc """
  Grants (`:grant`) or revokes (`:revoke`) `permission` on `target`, as
  `actor`, with `reason`. The resource's policy decides.
  """
  @spec set(Operator.t(), permission(), :grant | :revoke, String.t(), Operator.t()) ::
          {:ok, Operator.t()} | {:error, term()}
  def set(%Operator{} = target, permission, direction, reason, actor)
      when direction in [:grant, :revoke] do
    target
    |> Ash.Changeset.for_update(Map.fetch!(permission, direction), %{reason: reason},
      actor: actor,
      domain: Operators
    )
    |> Ash.update()
  end
end
