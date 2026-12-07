defmodule LagrangeHost.LoopRows do
  @moduledoc """
  The rows a loop host declares (`deployment/FR-247`, `deployment/FR-264`):
  `lagrange_loop_owner`, one mapping, the loop owner, with its `name` and optionally
  the host profile's budget keys; `lagrange_loop_repos`, one row per product the owner loops
  on; and `lagrange_loop_claude_accounts`, the agent CLI accounts every loop shares, each
  a login `dir` or another Unix `user`'s default sign-in, never both.

  A key that names a credential refuses the declaration before any command runs. The refusal
  names the row and the key and never the value, so a pasted secret does not reach a log.
  The budget keys `lanes`, `plan`, `weekly_tokens` and `reserve`, and `forward_key`, the path
  of the key a mirror forwards with, are not credentials, whatever words their names hold.

  A repository row's `serve` names the staging the host serves for it (`deployment/FR-345`):
  `domain`, `port`, `release`, `migrate`, optionally `env`, `generate`, `user` and `name`. The
  names under `generate` are secrets the host makes, so they are not credentials either. The
  serve name, `serve.name` or else the row's name, names the staging's account, paths, unit,
  site and `lagrange-serve` argument, so it may not be a directory under `/etc` or `/var/lib`
  that the host roles own.
  """

  @budgets ~w(lanes plan weekly_tokens reserve forward_key)
  @credential ~r/pass|token|secret|key|credential|auth|cookie|session/i
  @account ~r/\A[a-z_][a-z0-9_-]{0,31}\z/
  @env_name ~r/\A[A-Za-z_][A-Za-z0-9_]*\z/
  @product ~r/\A[a-z][a-z0-9_-]*\z/
  @url_password ~r{://[^/@\s]*:[^/@\s]*@}
  @domain ~r/\A(?=.{1,253}\z)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9-]{2,63}\z/i
  @reserved_ports [22, 80, 443, 2019, 3900, 3901, 3902, 3903, 4000, 5432, 5433, 6432, 9000]
  @platform_dirs ~w(apt caddy cloud fstab garage gitconfig lagrange needrestart pgbackrest pgbouncer postgresql ssh stunnel subgid subuid systemd wireguard)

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
         :ok <- assets(repos, path),
         :ok <- headless_browsers(repos, path),
         {:ok, claude} <- rows(claude, "lagrange_loop_claude_accounts", path),
         :ok <- sign_ins(claude, path),
         :ok <- name(owner, path),
         :ok <- owner(owner, path),
         :ok <- serves(repos, owner, claude, path) do
      {:ok, %{owner: owner, repos: repos, claude: claude}}
    end
  end

  @doc "`lagrange_loop_canary_products`, unset or a list of product names (`deployment/FR-413`)."
  @spec canary_products(term(), Path.t()) :: :ok | {:error, String.t()}
  def canary_products(nil, _path), do: :ok

  def canary_products(names, path) do
    if is_list(names) and Enum.all?(names, &product_name?/1),
      do: :ok,
      else:
        {:error,
         "#{path}: lagrange_loop_canary_products is not a list of product names; " <>
           "give one, like [shop]"}
  end

  defp product_name?(name), do: is_binary(name) and Regex.match?(@product, name)

  @doc """
  The hand-written `lagrange_loop_repos` rows of `hand_path` merged by name with the rows the
  estate at `estate_path` gives (`deployment/FR-459`); a key both set is refused naming the
  row, the key and both files.
  """
  @spec merge(term(), [map()], Path.t(), Path.t()) :: {:ok, term()} | {:error, String.t()}
  def merge(hand, [], _hand_path, _estate_path), do: {:ok, hand}

  def merge(hand, generated, hand_path, estate_path) when is_list(hand) do
    by_name = Map.new(generated, &{&1["name"], &1})

    clash =
      for %{"name" => name} = row <- hand,
          gen = Map.get(by_name, name, %{}),
          key <- Enum.sort(Map.keys(row)),
          key != "name" and Map.has_key?(gen, key),
          do: {name, key}

    case clash do
      [{name, key} | _] ->
        {:error,
         "#{hand_path}: row #{name} of lagrange_loop_repos sets #{key}, which #{estate_path} " <>
           "declares too; remove it from one of the two"}

      [] ->
        names = for %{"name" => name} <- hand, do: name

        merged =
          Enum.map(hand, fn
            %{"name" => name} = row -> Map.merge(Map.get(by_name, name, %{}), row)
            row -> row
          end)

        {:ok, merged ++ Enum.reject(generated, &(&1["name"] in names))}
    end
  end

  def merge(hand, _generated, _hand_path, _estate_path), do: {:ok, hand}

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

  # A row's `assets` (`deployment/FR-358`): a relative directory of the clone, without `..`.
  defp assets(repos, path) do
    repos
    |> Enum.with_index(1)
    |> Enum.find_value(:ok, fn {row, index} ->
      case row do
        %{"assets" => value} ->
          if relative_dir?(value),
            do: nil,
            else:
              {:error,
               "#{path}: row #{label(row, index)} of lagrange_loop_repos has an assets that is not " <>
                 "a relative directory without ..; give the directory of the lock file"}

        _ ->
          nil
      end
    end)
  end

  # A row's `headless_browser` (`deployment/FR-1609`): a Chrome for Testing version, its archive's sha256 and the
  # command it puts on the PATH; one version per command on a host.
  defp headless_browsers(repos, path) do
    declared =
      for {%{"headless_browser" => value} = row, index} <- Enum.with_index(repos, 1),
          do: {label(row, index), value}

    case Enum.find(declared, fn {_label, value} -> not headless_browser?(value) end) do
      nil ->
        one_version_per_command(declared, path)

      {label, _value} ->
        {:error,
         "#{path}: row #{label} of lagrange_loop_repos has a headless_browser that is not " <>
           "{source: chrome_for_testing, version: A.B.C.D, sha256: 64 hex digits, command: a name}; " <>
           "give the version and the sha256 of its linux64 archive"}
    end
  end

  defp headless_browser?(
         %{"source" => "chrome_for_testing", "version" => version, "sha256" => sha} = value
       )
       when is_binary(version) and is_binary(sha) do
    Map.keys(value) -- ~w(source version sha256 command) == [] and
      Regex.match?(~r/\A\d+(\.\d+){3}\z/, version) and Regex.match?(~r/\A[0-9a-f]{64}\z/, sha) and
      Regex.match?(~r/\A[a-z][a-z0-9_-]*\z/, to_string(Map.get(value, "command", "chrome")))
  end

  defp headless_browser?(_value), do: false

  defp one_version_per_command(declared, path) do
    declared
    |> Enum.group_by(fn {_label, value} -> Map.get(value, "command", "chrome") end)
    |> Enum.find_value(:ok, fn {command, rows} ->
      case rows |> Enum.uniq_by(fn {_label, value} -> Map.delete(value, "command") end) do
        [_] ->
          nil

        [{a, _}, {b, _} | _] ->
          {:error,
           "#{path}: rows #{a} and #{b} of lagrange_loop_repos declare different headless browsers " <>
             "as #{command}; give them one version or different commands"}
      end
    end)
  end

  defp relative_dir?(value) when is_binary(value) do
    value != "" and Path.type(value) == :relative and ".." not in Path.split(value) and
      not String.contains?(value, ["\n", "\r"])
  end

  defp relative_dir?(_value), do: false

  @doc "The name a serving row's staging goes by: `serve.name`, else the row's name."
  @spec serve_name(String.t(), map()) :: term()
  def serve_name(_name, %{"name" => name}), do: name
  def serve_name(name, _serve), do: name

  @doc "The account that runs a serving row's staging: `serve.user`, else its serve name and `-stage`."
  @spec serve_user(String.t(), map()) :: term()
  def serve_user(_name, %{"user" => user}), do: user
  def serve_user(name, serve), do: serve_name(name, serve) <> "-stage"

  # A row's `serve` (`deployment/FR-345`, design D7).
  defp serves(repos, owner, claude, path) do
    taken = [owner["name"] | for(%{"user" => user} <- claude, do: user)]

    repos
    |> Enum.with_index(1)
    |> Enum.find_value(:ok, fn
      {%{"serve" => serve} = row, index} ->
        name = label(row, index)

        if reason = serve_refusal(name, serve, taken),
          do: {:error, "#{path}: row #{name} of lagrange_loop_repos #{reason}"}

      _row ->
        nil
    end)
  end

  defp serve_refusal(_name, serve, _taken) when not is_map(serve),
    do: "has a serve that is not a map; give it domain, port, release and migrate"

  # The sudoers entries name the serve name first; a name like `--link` would reach another
  # form of lagrange-serve (`deployment/FR-404`).
  defp serve_refusal(name, serve, taken) do
    serve_name = serve_name(name, serve)
    account? = is_binary(serve_name) and Regex.match?(@account, serve_name)

    cond do
      not account? and Map.has_key?(serve, "name") ->
        "has the serve name #{inspect(serve_name)}, which is no account name; a staging is " <>
          "named like shop or shop_two"

      not account? ->
        "has a row name that is no account name; a serving row is named like shop or shop_two"

      serve_name in @platform_dirs ->
        "has the serve name #{serve_name}, whose /etc/#{serve_name} or /var/lib/#{serve_name} " <>
          "the host roles own; set serve.name to a name of its own"

      true ->
        serve_keys_refusal(serve, serve_user(name, serve), taken)
    end
  end

  defp serve_keys_refusal(serve, user, taken) do
    cond do
      key = Enum.find(~w(domain port release migrate), &(serve[&1] in [nil, ""])) ->
        "has a serve without #{key}; a staging needs domain, port, release and migrate"

      not (is_binary(serve["domain"]) and serve["domain"] =~ @domain) ->
        "has a serve domain that is no host name; give one like shop.example.org"

      serve["port"] in reserved_ports() ->
        "has the serve port #{serve["port"]}, which the host reserves for a service or a " <>
          "slot; pick another"

      not (is_integer(serve["port"]) and serve["port"] in 1024..65_535) ->
        "has a serve port that is not a number from 1024 to 65535; give one"

      not (is_binary(serve["release"]) and serve["release"] =~ ~r/\A[a-z][a-z0-9_]*\z/) ->
        "has a serve release that is no release name; give the name under rel/ or releases:"

      not is_binary(serve["migrate"]) or serve["migrate"] =~ ~r/[\r\n]/ ->
        "has a serve migrate that is not one line of Elixir; give one"

      not (is_binary(user) and Regex.match?(@account, user)) or user in taken ->
        "has the serve account #{inspect(user)}, which is no account name or names the loop " <>
          "owner or a pool user; set serve.user to a new account name"

      reason = serve_env(serve["env"]) ->
        reason

      not generate?(serve["generate"]) ->
        "has a serve generate that is not a list of env names; list names like SECRET_KEY_BASE, " <>
          "or {name: LAGRANGE_SECRET_KEY, bytes: 32} for a key of a set size"

      true ->
        nil
    end
  end

  defp serve_env(nil), do: nil

  defp serve_env(env) when is_map(env),
    do: Enum.find_value(env, fn {name, value} -> env_refusal(to_string(name), value) end)

  defp serve_env(_env), do: "has a serve env that is not a map; give it one"

  defp generate?(nil), do: true

  defp generate?(names) when is_list(names), do: Enum.all?(names, &generated?/1)

  defp generate?(_names), do: false

  defp generated?(%{"name" => name, "bytes" => bytes} = item) when map_size(item) == 2,
    do: generated?(name) and is_integer(bytes) and bytes in 16..128

  defp generated?(name), do: is_binary(name) and Regex.match?(@env_name, name)

  defp reserved_ports do
    {:ok, rows} =
      LagrangeHost.Allocation.rows(for i <- 0..15, do: %{"name" => "t#{i}", "index" => i})

    @reserved_ports ++ Enum.flat_map(rows, &LagrangeHost.Allocation.ports/1)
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
