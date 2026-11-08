defmodule LagrangeHost.LoopRows do
  @moduledoc """
  The rows a loop host declares (`deployment/FR-247`, `deployment/FR-264`):
  `lagrange_loop_accounts`, exactly one row, the loop owner, with its `name` and optionally
  the host profile's budget keys; `lagrange_loop_repos`, one row per product the owner loops
  on; and `lagrange_loop_claude_accounts`, the agent CLI accounts every loop shares.

  A key that names a credential refuses the declaration before any command runs. The refusal
  names the row and the key and never the value, so a pasted secret does not reach a log.
  The budget keys `lanes`, `plan`, `weekly_tokens` and `reserve` are not credentials,
  whatever words their names hold.
  """

  @budgets ~w(lanes plan weekly_tokens reserve)
  @credential ~r/pass|token|secret|key|credential|auth|cookie|session/i
  @account ~r/\A[a-z_][a-z0-9_-]{0,31}\z/

  @type rows :: %{accounts: [map()], repos: [map()], claude: [map()]}

  @doc "The rows, or the first refusal, naming `path`, the inventory they came from."
  @spec check(term(), term(), term(), Path.t()) :: {:ok, rows()} | {:error, String.t()}
  def check(accounts, repos, claude, path) do
    with {:ok, accounts} <- rows(accounts, "lagrange_loop_accounts", path),
         {:ok, repos} <- rows(repos, "lagrange_loop_repos", path),
         {:ok, claude} <- rows(claude, "lagrange_loop_claude_accounts", path),
         :ok <- accounts(accounts, path),
         :ok <- owner(accounts, path) do
      {:ok, %{accounts: accounts, repos: repos, claude: claude}}
    end
  end

  defp rows(rows, variable, path) when is_list(rows) do
    rows
    |> Enum.with_index(1)
    |> Enum.find_value({:ok, rows}, fn
      {%{} = row, index} ->
        case Enum.find(Map.keys(row), &credential?/1) do
          nil -> nil
          key -> {:error, refusal(variable, label(row, index), key, path)}
        end

      {_row, index} ->
        {:error, "#{path}: row #{index} of #{variable} is not a map"}
    end)
  end

  defp rows(_other, variable, path), do: {:error, "#{path}: #{variable} is not a list of rows"}

  defp credential?(key), do: key not in @budgets and Regex.match?(@credential, to_string(key))

  defp label(%{"name" => name}, _index) when is_binary(name), do: name
  defp label(_row, index), do: "number #{index}"

  defp refusal(variable, label, key, path) do
    "#{path}: row #{label} of #{variable} has the key #{key}, which names a credential; " <>
      "a loop host holds none, so remove the key"
  end

  defp accounts(accounts, path) do
    Enum.find_value(accounts, :ok, fn row ->
      name = row["name"]

      if is_binary(name) and Regex.match?(@account, name),
        do: nil,
        else: {:error, "#{path}: a row of lagrange_loop_accounts has no usable account `name`"}
    end)
  end

  defp owner([_, %{} = second | _], path) do
    {:error,
     "#{path}: lagrange_loop_accounts lists #{label(second, 2)} after the loop owner; " <>
       "a loop host has one owner, so list the owner alone and name every further sign-in " <>
       "in lagrange_loop_claude_accounts"}
  end

  defp owner([%{"repos" => _} = row], path),
    do:
      {:error,
       "#{path}: the loop owner #{label(row, 1)} has `repos`; the owner works in every " <>
         "repository of lagrange_loop_repos, so remove the key"}

  defp owner([%{"watch" => _} = row], path),
    do:
      {:error,
       "#{path}: the loop owner #{label(row, 1)} has `watch`; a product's loop runs when its " <>
         "repository row sets `watch: true`, so move the key there"}

  defp owner(_accounts, _path), do: :ok
end
