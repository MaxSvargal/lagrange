defmodule Lagrange.Loop.Agent.Kind do
  @moduledoc """
  The adapter contract a harness kind declares (`model-access/FR-075`,
  `model-access/FR-076`, design D2 of `schedule-coder-turns-across-credentials`).

  A kind's `contract/0` names, for each item (`:turn`, `:tools`, `:mcp`, `:guards`, `:limits`,
  `:usage`, `:skill`), the mechanism
  that meets it, or `:none` when the kind cannot. `:usage` answers
  `:per_model` or `:not_reported`, both declared answers. `check/1` lists
  the items a kind leaves unmet, so the loop refuses its provider by name
  and item; `refusal/2` names the deny hook a kind with no guard mechanism
  cannot keep for a product.
  """
  @moduledoc tier: :extension

  @type name :: :claude_cli | :codex_cli | :cursor_cli | :api
  @type item :: :turn | :tools | :mcp | :guards | :limits | :usage | :skill
  @type contract :: %{required(item()) => String.t() | :per_model | :not_reported | :none}
  @type usage ::
          %{optional(String.t()) => %{optional(atom()) => non_neg_integer()}} | :not_reported

  @items [:turn, :tools, :mcp, :guards, :limits, :usage, :skill]

  # The items an agent's declaration leaves unmet: missing, `:none`, or
  # `:usage` not one of `:per_model` and `:not_reported`. Guards are not
  # listed here: a kind with no guard mechanism is refused only for a product
  # whose settings hold a deny hook (`refusal/2`). An agent with no
  # declaration meets nothing. Called by the provider check of task 3.1.
  @doc false
  @spec check(module()) :: :ok | {:error, [item()]}
  def check(agent) do
    Code.ensure_loaded(agent)

    contract =
      if function_exported?(agent, :contract, 0), do: agent.contract(), else: %{}

    unmet =
      for item <- @items -- [:guards],
          not met?(item, Map.get(contract, item, :none)),
          do: item

    if unmet == [], do: :ok, else: {:error, unmet}
  end

  # The CLI versions the kind's recorded fixtures cover (`coding-loop/FR-184`):
  # its `versions/0`, none when it declares none.
  @doc false
  @spec versions(module()) :: [String.t()]
  def versions(agent) do
    Code.ensure_loaded(agent)
    if function_exported?(agent, :versions, 0), do: agent.versions(), else: []
  end

  defp met?(:usage, value), do: value in [:per_model, :not_reported]
  defp met?(_item, value), do: is_binary(value) and value != ""

  # Whether an agent may serve a product whose project settings file is
  # `settings`: `:ok`, or `{:error, hook}` naming the first `PreToolUse` hook
  # command the product declares when the kind declares `:none` for guards
  # (`model-access/FR-075/S4`).
  @doc false
  @spec refusal(module(), Path.t()) :: :ok | {:error, String.t()}
  def refusal(agent, settings) do
    contract = if function_exported?(agent, :contract, 0), do: agent.contract(), else: %{}

    case {Map.get(contract, :guards, :none), deny_hooks(settings)} do
      {:none, [hook | _]} -> {:error, hook}
      _ -> :ok
    end
  end

  # The `PreToolUse` hook commands of a project settings file, in order.
  defp deny_hooks(settings) do
    with {:ok, text} <- File.read(settings),
         {:ok, %{"hooks" => %{"PreToolUse" => groups}}} when is_list(groups) <- JSON.decode(text) do
      for %{"hooks" => hooks} when is_list(hooks) <- groups,
          %{"command" => command} when is_binary(command) <- hooks,
          do: command
    else
      _ -> []
    end
  end
end
