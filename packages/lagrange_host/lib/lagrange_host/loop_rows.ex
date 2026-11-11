defmodule LagrangeHost.LoopRows do
  @moduledoc """
  The rows a loop host declares (`deployment/FR-247`, `deployment/FR-264`):
  `lagrange_loop_owner`, one mapping, the loop owner, with its `name` and optionally
  the host profile's budget keys; `lagrange_loop_repos`, one row per product the owner loops
  on; and `lagrange_loop_claude_accounts`, the agent CLI accounts every loop shares, each
  a login `dir` or another Unix `user`'s default sign-in, never both.

  A key that names a credential refuses the declaration before any command runs. The refusal
  names the row and the key and never the value, so a pasted secret does not reach a log.
  The budget keys `lanes`, `plan`, `weekly_tokens` and `reserve` are not credentials,
  whatever words their names hold.
  """

  @budgets ~w(lanes plan weekly_tokens reserve)
  @credential ~r/pass|token|secret|key|credential|auth|cookie|session/i
  @account ~r/\A[a-z_][a-z0-9_-]{0,31}\z/
  @env_name ~r/\A[A-Za-z_][A-Za-z0-9_]*\z/
  @url_password ~r{://[^/@\s]*:[^/@\s]*@}

  @type rows :: %{owner: map(), repos: [map()], claude: [map()]}

  @doc """
  The rows, or the first refusal, naming `path`, the inventory they came from. `old` is
  what the declaration sets `lagrange_loop_accounts` to, refused when set.
  """
  @spec check(term(), term(), term(), term(), Path.t()) :: {:ok, rows()} | {:error, String.t()}
  def check(owner, old, repos, claude, path) do
    with :ok <- old(old, path),
         :ok <- one(owner, path),
         {:ok, [owner]} <- rows([owner], "lagrange_loop_owner", path),
         {:ok, repos} <- rows(repos, "lagrange_loop_repos", path),
         :ok <- envs(repos, path),
         :ok <- insteadofs(repos, path),
         :ok <- checkouts(repos, path),
         {:ok, claude} <- rows(claude, "lagrange_loop_claude_accounts", path),
         :ok <- sign_ins(claude, path),
         :ok <- name(owner, path),
         :ok <- owner(owner, path) do
      {:ok, %{owner: owner, repos: repos, claude: claude}}
    end
  end

  defp one(%{}, _path), do: :ok

  defp one(nil, path),
    do: {:error, "#{path}: lagrange_loop_owner is not set; name the loop owner there"}

  defp one(_owner, path),
    do: {:error, "#{path}: lagrange_loop_owner is one mapping, the loop owner"}

  defp old(nil, _path), do: :ok

  defp old(_rows, path) do
    {:error,
     "#{path}: lagrange_loop_accounts is gone; set the one loop owner in lagrange_loop_owner " <>
       "and name every further sign-in in lagrange_loop_claude_accounts"}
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

  # A row's `env` (`deployment/FR-301`): names a unit takes, values on one line, no credential.
  defp envs(repos, path) do
    repos
    |> Enum.with_index(1)
    |> Enum.find_value(:ok, fn {row, index} -> env(row, label(row, index), path) end)
  end

  defp env(%{"env" => env}, label, path) when is_map(env) do
    Enum.find_value(env, fn {name, value} ->
      if reason = env_refusal(to_string(name), value),
        do: {:error, "#{path}: row #{label} of lagrange_loop_repos #{reason}"}
    end)
  end

  defp env(%{"env" => _}, label, path),
    do: {:error, "#{path}: row #{label} of lagrange_loop_repos has an env that is not a map"}

  defp env(_row, _label, _path), do: nil

  defp env_refusal(name, value) do
    cond do
      not Regex.match?(@env_name, name) or Regex.match?(@credential, name) ->
        "has the env name #{name}, which is no variable name or names a credential; a loop " <>
          "host holds no credential, so remove it"

      not (is_binary(value) or is_number(value) or is_boolean(value)) or
          to_string(value) =~ ~r/[\r\n]/ ->
        "has env #{name} whose value is not one line of text; give it one"

      to_string(value) =~ @url_password ->
        "has env #{name} whose URL holds a password; a loop reaches its database by peer " <>
          "or socket auth, so drop the password"

      true ->
        nil
    end
  end

  # A row's `git_insteadof` (`deployment/FR-302`): urls each naming a repository row, no password.
  defp insteadofs(repos, path) do
    names = for %{"name" => name} <- repos, do: name

    repos
    |> Enum.with_index(1)
    |> Enum.find_value(:ok, fn {row, index} ->
      if reason = insteadof_refusal(row, names),
        do: {:error, "#{path}: row #{label(row, index)} of lagrange_loop_repos #{reason}"}
    end)
  end

  defp insteadof_refusal(%{"git_insteadof" => urls}, names) do
    cond do
      not (is_list(urls) and Enum.all?(urls, &is_binary/1)) ->
        "has a git_insteadof that is not a list of urls; give it one"

      Enum.any?(urls, &(&1 =~ @url_password)) ->
        "has a git_insteadof url holding a password; a loop fetches from its mirror, so drop it"

      url = Enum.find(urls, &(mirror(&1) not in names)) ->
        "has the git_insteadof url #{url}, which names no repository row #{mirror(url)}; " <>
          "a url fetches from the mirror of the row it names"

      true ->
        nil
    end
  end

  defp insteadof_refusal(_row, _names), do: nil

  defp mirror(url),
    do: url |> String.split("/") |> List.last() |> String.replace_suffix(".git", "")

  # A row's `checkout` (`deployment/FR-305`): a boolean.
  defp checkouts(repos, path) do
    repos
    |> Enum.with_index(1)
    |> Enum.find_value(:ok, fn {row, index} ->
      case row do
        %{"checkout" => value} when not is_boolean(value) ->
          {:error,
           "#{path}: row #{label(row, index)} of lagrange_loop_repos has a checkout that is not " <>
             "true or false; give it one"}

        _ ->
          nil
      end
    end)
  end

  defp sign_ins(claude, path) do
    claude
    |> Enum.with_index(1)
    |> Enum.find_value(:ok, fn
      {%{"user" => _, "dir" => _} = row, index} ->
        {:error,
         "#{path}: row #{label(row, index)} of lagrange_loop_claude_accounts has both `user` " <>
           "and `dir`; a row is another user's default sign-in (`user`) or a login directory " <>
           "(`dir`), so keep one"}

      _row ->
        nil
    end)
  end

  defp name(owner, path) do
    name = owner["name"]

    if is_binary(name) and Regex.match?(@account, name),
      do: :ok,
      else: {:error, "#{path}: lagrange_loop_owner has no usable account `name`"}
  end

  defp owner(%{"repos" => _} = row, path),
    do:
      {:error,
       "#{path}: the loop owner #{label(row, 1)} has `repos`; the owner works in every " <>
         "repository of lagrange_loop_repos, so remove the key"}

  defp owner(%{"watch" => _} = row, path),
    do:
      {:error,
       "#{path}: the loop owner #{label(row, 1)} has `watch`; a product's loop runs when its " <>
         "repository row sets `watch: true`, so move the key there"}

  defp owner(_owner, _path), do: :ok
end
