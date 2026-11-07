defmodule LagrangeHost.LoopRows do
  @moduledoc """
  The rows a loop host declares (`deployment/FR-247`): `lagrange_loop_accounts`, one row per
  account with its `name`, the `repos` it works in and optionally the host profile's budget
  keys, and `lagrange_loop_repos`, one row per shared repository.

  A key that names a credential refuses the declaration before any command runs. The refusal
  names the row and the key and never the value, so a pasted secret does not reach a log.
  The budget keys `lanes`, `plan`, `weekly_tokens` and `reserve` are not credentials,
  whatever words their names hold.
  """

  @budgets ~w(lanes plan weekly_tokens reserve)
  @credential ~r/pass|token|secret|key|credential|auth|cookie|session/i
  @account ~r/\A[a-z_][a-z0-9_-]{0,31}\z/

  @type rows :: %{accounts: [map()], repos: [map()]}

  @doc "The rows, or the first refusal, naming `path`, the inventory they came from."
  @spec check(term(), term(), Path.t()) :: {:ok, rows()} | {:error, String.t()}
  def check(accounts, repos, path) do
    with {:ok, accounts} <- rows(accounts, "lagrange_loop_accounts", path),
         {:ok, repos} <- rows(repos, "lagrange_loop_repos", path),
         :ok <- accounts(accounts, path) do
      {:ok, %{accounts: accounts, repos: repos}}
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
end
