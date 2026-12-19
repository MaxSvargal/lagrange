defmodule Gatehouse.Estate do
  @moduledoc """
  The estate: one file declaring every host and repository of the platform
  and how they connect (`deployment/FR-491`), read without evaluating code,
  and the one lookup every command uses to find it and its own repository
  (`deployment/FR-492`).
  """
  @moduledoc tier: :public

  @host_copy "/etc/lagrange/platform.exs"

  @top ~w(version remotes hosts repos)a
  @remote_keys ~w(mirror public)a
  @host_keys ~w(address user loop_owner mirror_root loops prepush steward)a
  @repo_keys ~w(role host branch public forward pins loop prepush checkout staging steward dir person_delegate)a
  @roles ~w(platform product library)a
  @raises ~w(manual after_green_main after_main)a
  @pointer_keys ~w(estate root dirs)a

  @type repo :: %{
          name: String.t(),
          role: atom(),
          host: String.t() | nil,
          branch: String.t(),
          public: String.t() | nil,
          forward: {:to, :public} | {:never, String.t()} | nil,
          pins: %{String.t() => atom()},
          mirror_url: String.t() | nil,
          consumers: [String.t()],
          dir: String.t() | nil,
          keys: keyword()
        }

  @type t :: %{
          file: Path.t(),
          version: term(),
          remotes: %{mirror: String.t(), public: String.t()},
          hosts: %{String.t() => map()},
          repos: %{String.t() => repo()}
        }

  @type located :: %{
          estate: t(),
          source: :env | :host_copy | :pointer,
          file: Path.t(),
          pointer: Path.t() | nil,
          repo: String.t() | nil,
          rule: :remote_url | :dir_name | nil,
          dir: Path.t() | nil,
          dirs: %{String.t() => Path.t()}
        }

  @doc """
  Reads the estate at `file`: `{:ok, estate}`, or `{:error, message}` naming
  the file, the key path and the line of what it refuses.
  """
  @spec read(Path.t()) :: {:ok, t()} | {:error, String.t()}
  def read(file) do
    with {:ok, value, lines} <- literal_file(file),
         :ok <- credentials(value, [], file, lines),
         {:ok, estate} <- schema(value, file, lines) do
      {:ok, estate}
    end
  end

  @doc "The host copy's path, `#{@host_copy}` unless the `:estate_host_copy` override names another."
  @spec host_copy() :: Path.t()
  def host_copy, do: Gatehouse.Config.override(:estate_host_copy) || @host_copy

  @doc "The workstation pointer's path: `$XDG_CONFIG_HOME/lagrange/estate.exs`, else under `~/.config`."
  @spec pointer() :: Path.t()
  def pointer do
    case Gatehouse.Config.env("XDG_CONFIG_HOME") do
      dir when is_binary(dir) and dir != "" -> Path.join(dir, "lagrange/estate.exs")
      _ -> Path.join(home(), ".config/lagrange/estate.exs")
    end
  end

  defp home, do: Gatehouse.Config.env("HOME") || System.user_home!()

  @doc """
  The person's standing grant for `root`'s repository, the estate's
  `person_delegate: [to: :orchestrator, grant: N]` (`coding-loop/FR-10302`), or nil.
  """
  @spec person_grant(Path.t()) :: String.t() | nil
  def person_grant(root) do
    with {:ok, %{estate: estate, repo: repo}} when is_binary(repo) <- locate(root),
         [_ | _] = keys <- get_in(estate.repos, [repo, :keys, :person_delegate]),
         :orchestrator <- keys[:to],
         grant when not is_nil(grant) <- keys[:grant] do
      to_string(grant)
    else
      _ -> nil
    end
  end

  @doc """
  Finds the estate from `cwd`: the file `LAGRANGE_ESTATE` names, else the
  host copy, else the file the workstation pointer names, and the estate
  repository `cwd`'s checkout is, by a remote's URL, else by its directory's
  name. `:none` when no source exists.
  """
  @spec locate(Path.t()) :: {:ok, located()} | :none | {:error, String.t()}
  def locate(cwd \\ File.cwd!()) do
    with {:ok, source, file, pointer} <- source() do
      with {:ok, estate} <- read(file) do
        {:ok, place(estate, source, file, pointer, cwd)}
      end
    end
  end

  defp source do
    env = Gatehouse.Config.env("LAGRANGE_ESTATE")

    cond do
      is_binary(env) and env != "" and File.regular?(env) ->
        {:ok, :env, Path.expand(env), nil}

      File.regular?(host_copy()) ->
        {:ok, :host_copy, host_copy(), nil}

      File.regular?(pointer()) ->
        with {:ok, keys} <- read_pointer(pointer()) do
          case keys[:estate] do
            file when is_binary(file) ->
              {:ok, :pointer, Path.expand(file, Path.dirname(pointer())),
               Map.put(keys, :path, pointer())}

            _ ->
              {:error, "#{pointer()}: no `estate:` path"}
          end
        end

      true ->
        :none
    end
  end

  defp read_pointer(file) do
    with {:ok, value, lines} <- literal_file(file),
         :ok <- credentials(value, [], file, lines),
         {:ok, keys} <- pairs(value, [], file, lines),
         :ok <- known(keys, @pointer_keys, [], file, lines),
         {:ok, dirs} <- named(Keyword.get(keys, :dirs, []), [:dirs], file, lines),
         :ok <- strings(keys, [:estate, :root], [], file, lines),
         :ok <- dir_strings(dirs, file, lines) do
      {:ok, %{estate: keys[:estate], root: keys[:root], dirs: dirs}}
    end
  end

  defp dir_strings(dirs, file, lines) do
    case Enum.find(Enum.sort(dirs), fn {_name, dir} -> not is_binary(dir) end) do
      nil -> :ok
      {name, _dir} -> refuse(file, lines, ["dirs", name], "is not a string")
    end
  end

  defp place(estate, source, file, pointer, cwd) do
    pointer = pointer || %{root: nil, dirs: %{}}
    top = git(cwd, ~w(rev-parse --show-toplevel))
    root = pointer[:root] || main_parent(cwd, top)
    urls = remote_urls(cwd)

    dirs =
      Map.new(estate.repos, fn {name, repo} ->
        dir =
          case pointer.dirs do
            %{^name => dir} -> dir
            _ -> repo.dir || (root && Path.join(root, name))
          end

        {name, dir && Path.expand(dir)}
      end)

    {repo, rule} = current(estate, urls, top, dirs)

    %{
      estate: estate,
      source: source,
      file: file,
      pointer: pointer[:path],
      repo: repo,
      rule: rule,
      dir: repo && dirs[repo],
      dirs: dirs
    }
  end

  defp current(estate, urls, top, dirs) do
    by_url =
      Enum.find(Enum.sort(estate.repos), fn {_name, repo} ->
        Enum.any?([repo.mirror_url, repo.public], &(&1 != nil and &1 in urls))
      end)

    by_dir =
      top &&
        Enum.find(Enum.sort(estate.repos), fn {name, _repo} ->
          name == Path.basename(top) or dirs[name] == Path.expand(top)
        end)

    cond do
      by_url -> {elem(by_url, 0), :remote_url}
      by_dir -> {elem(by_dir, 0), :dir_name}
      true -> {nil, nil}
    end
  end

  defp main_parent(_cwd, nil), do: nil

  defp main_parent(cwd, top) do
    case git(cwd, ~w(rev-parse --path-format=absolute --git-common-dir)) do
      nil -> Path.dirname(top)
      common -> common |> Path.dirname() |> Path.dirname()
    end
  end

  defp remote_urls(cwd) do
    case System.cmd("git", ["config", "--get-regexp", ~S(^remote\..*\.url$)],
           cd: cwd,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        for line <- String.split(out, "\n", trim: true),
            [_key, url] <- [String.split(line, " ", parts: 2)],
            do: String.trim(url)

      _ ->
        []
    end
  rescue
    _ -> []
  end

  defp git(cwd, args) do
    case System.cmd("git", args, cd: cwd, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  rescue
    _ -> nil
  end

  # deployment/FR-491 D2: parsed, never evaluated; only literals pass.
  defp literal_file(file) do
    encoder = fn literal, meta -> {:ok, {:__block__, meta, [literal]}} end

    with {:ok, text} <- read_text(file),
         {:ok, ast} <- parse(text, file, encoder) do
      case literal(ast, [], %{}) do
        {:ok, value, lines} -> {:ok, value, lines}
        {:error, line, what} -> {:error, "#{file}:#{line}: #{what}"}
      end
    end
  end

  defp read_text(file) do
    case File.read(file) do
      {:ok, text} -> {:ok, text}
      {:error, reason} -> {:error, "#{file}: #{:file.format_error(reason)}"}
    end
  end

  defp parse(text, file, encoder) do
    case Code.string_to_quoted(text, file: file, literal_encoder: encoder, emit_warnings: false) do
      {:ok, ast} ->
        {:ok, ast}

      {:error, {meta, message, token}} ->
        {:error, "#{file}:#{line(meta)}: #{inspect(message)}#{token}"}
    end
  end

  defp line(meta) when is_list(meta), do: meta[:line]
  defp line(line), do: line

  defp literal({:__block__, meta, [value]}, path, lines),
    do: inner(value, path, Map.put_new(lines, path, meta[:line]), meta[:line])

  defp literal({:%{}, meta, pairs}, path, lines) do
    lines = Map.put_new(lines, path, meta[:line])

    Enum.reduce_while(pairs, {:ok, %{}, lines}, fn {key, value}, {:ok, map, lines} ->
      with {:ok, key, lines} <- literal(key, path, lines),
           {:ok, value, lines} <- literal(value, path ++ [segment(key)], lines) do
        {:cont, {:ok, Map.put(map, key, value), lines}}
      else
        error -> {:halt, error}
      end
    end)
  end

  defp literal({key, value}, path, lines) do
    with {:ok, key, lines} <- literal(key, path, lines),
         {:ok, value, lines} <- literal(value, path ++ [segment(key)], lines) do
      {:ok, {key, value}, lines}
    end
  end

  defp literal({_name, meta, _args} = expr, _path, _lines) when is_list(meta),
    do:
      {:error, meta[:line],
       "`#{Macro.to_string(expr)}` is not a literal; the estate holds only literals"}

  defp literal(value, path, lines), do: inner(value, path, lines, nil)

  defp inner(value, _path, lines, _line)
       when is_binary(value) or is_atom(value) or is_integer(value),
       do: {:ok, value, lines}

  defp inner(list, path, lines, _line) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, [], lines}, fn {item, i}, {:ok, acc, lines} ->
      item_path = if keyword_item?(item), do: path, else: path ++ [Integer.to_string(i)]

      case literal(item, item_path, lines) do
        {:ok, value, lines} -> {:cont, {:ok, [value | acc], lines}}
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, values, lines} -> {:ok, Enum.reverse(values), lines}
      error -> error
    end
  end

  defp inner({key, value}, path, lines, _line), do: literal({key, value}, path, lines)

  defp inner(value, _path, _lines, line),
    do: {:error, line, "`#{inspect(value)}` is not a literal the estate takes"}

  defp keyword_item?({{:__block__, _, [key]}, _value}) when is_atom(key), do: true
  defp keyword_item?({key, _value}) when is_atom(key), do: true
  defp keyword_item?(_item), do: false

  defp segment(key) when is_atom(key) or is_binary(key), do: to_string(key)
  defp segment(key), do: inspect(key)

  # A password in a URL or key material anywhere in the file is refused by its path.
  defp credentials(value, path, file, lines) when is_map(value) or is_list(value) do
    value
    |> Enum.with_index()
    |> Enum.reduce_while(:ok, fn {item, i}, :ok ->
      result =
        case item do
          {key, inner} when is_atom(key) or is_binary(key) ->
            credentials(inner, path ++ [segment(key)], file, lines)

          inner ->
            credentials(inner, path ++ [Integer.to_string(i)], file, lines)
        end

      if result == :ok, do: {:cont, :ok}, else: {:halt, result}
    end)
  end

  defp credentials(value, path, file, lines) when is_binary(value) do
    cond do
      String.contains?(value, "-----BEGIN") ->
        refuse(file, lines, path, "holds key material; the estate names no key")

      Regex.match?(~r{[a-z][a-z0-9+.-]*://[^/@\s:]+:[^/@\s]+@}i, value) ->
        refuse(file, lines, path, "holds a password in a URL; the estate holds no credential")

      true ->
        :ok
    end
  end

  defp credentials(_value, _path, _file, _lines), do: :ok

  defp schema(value, file, lines) do
    with {:ok, top} <- pairs(value, [], file, lines),
         :ok <- known(top, @top, [], file, lines),
         {:ok, remotes} <- remotes(Keyword.get(top, :remotes, []), file, lines),
         {:ok, hosts} <- named(Keyword.get(top, :hosts, []), [:hosts], file, lines),
         {:ok, hosts} <- each(hosts, ["hosts"], file, lines, &host/4),
         {:ok, repos} <- named(Keyword.get(top, :repos, []), [:repos], file, lines),
         {:ok, repos} <- each(repos, ["repos"], file, lines, &repo(&1, &2, &3, &4, hosts)),
         :ok <- pins_declared(repos, file, lines) do
      repos = derive(repos, hosts)
      {:ok, %{file: file, version: top[:version], remotes: remotes, hosts: hosts, repos: repos}}
    end
  end

  defp remotes(value, file, lines) do
    with {:ok, keys} <- pairs(value, ["remotes"], file, lines),
         :ok <- known(keys, @remote_keys, ["remotes"], file, lines),
         :ok <- strings(keys, @remote_keys, ["remotes"], file, lines) do
      {:ok, %{mirror: keys[:mirror] || "server", public: keys[:public] || "origin"}}
    end
  end

  defp host(name, keys, file, lines) do
    path = ["hosts", name]

    with :ok <- known(keys, @host_keys, path, file, lines),
         :ok <- required(keys, [:address, :user], path, file, lines),
         :ok <- strings(keys, [:address, :user, :loop_owner, :mirror_root], path, file, lines),
         :ok <- sub(keys, :prepush, [dir: :string, seats: :integer], path, file, lines),
         :ok <- sub(keys, :steward, [checkouts: :any], path, file, lines) do
      {:ok,
       %{
         name: name,
         address: keys[:address],
         user: keys[:user],
         loop_owner: keys[:loop_owner] || keys[:user],
         mirror_root: keys[:mirror_root] || "/srv/git",
         loops: keys[:loops],
         prepush: keys[:prepush],
         steward: keys[:steward]
       }}
    end
  end

  defp repo(name, keys, file, lines, hosts) do
    path = ["repos", name]

    with :ok <- known(keys, @repo_keys, path, file, lines),
         :ok <- required(keys, [:role], path, file, lines),
         :ok <- strings(keys, [:host, :branch, :public, :dir], path, file, lines),
         :ok <- role(keys[:role], path, file, lines),
         :ok <- host_declared(keys[:host], hosts, path, file, lines),
         {:ok, forward} <- forward(keys[:forward], path ++ ["forward"], file, lines),
         {:ok, pins} <- pins(Keyword.get(keys, :pins, []), path ++ ["pins"], file, lines),
         :ok <- sub(keys, :staging, [serve: :string, deploy_on: :string], path, file, lines),
         :ok <- sub(keys, :person_delegate, [to: :any, grant: :any], path, file, lines),
         :ok <- steward(keys[:steward], path ++ ["steward"], file, lines) do
      {:ok,
       %{
         name: name,
         role: keys[:role],
         host: keys[:host],
         branch: keys[:branch] || "main",
         public: keys[:public],
         forward: forward,
         pins: pins,
         dir: keys[:dir],
         keys: keys
       }}
    end
  end

  defp role(role, _path, _file, _lines) when role in @roles, do: :ok

  defp role(role, path, file, lines),
    do:
      refuse(file, lines, path ++ ["role"], "`#{inspect(role)}` is not one of #{inspect(@roles)}")

  defp host_declared(nil, _hosts, _path, _file, _lines), do: :ok
  defp host_declared(host, hosts, _path, _file, _lines) when is_map_key(hosts, host), do: :ok

  defp host_declared(host, hosts, path, file, lines),
    do:
      refuse(
        file,
        lines,
        path ++ ["host"],
        "names host #{inspect(host)}, which is not declared (#{Enum.join(Enum.sort(Map.keys(hosts)), ", ")})"
      )

  defp forward(nil, _path, _file, _lines), do: {:ok, nil}

  defp forward(value, path, file, lines) do
    case pairs(value, path, file, lines) do
      {:ok, [to: :public]} ->
        {:ok, {:to, :public}}

      {:ok, [never: reason]} when is_binary(reason) ->
        if String.trim(reason) != "",
          do: {:ok, {:never, reason}},
          else: refuse(file, lines, path, "`never:` needs a reason")

      {:ok, _other} ->
        refuse(file, lines, path, "is neither `[to: :public]` nor `[never: REASON]`")

      error ->
        error
    end
  end

  defp pins(value, path, file, lines) do
    with {:ok, named} <- named(value, path, file, lines) do
      Enum.reduce_while(named, {:ok, %{}}, fn {dep, keys}, {:ok, acc} ->
        case pairs(keys, path ++ [dep], file, lines) do
          {:ok, [raise: mode]} when mode in @raises ->
            {:cont, {:ok, Map.put(acc, dep, mode)}}

          {:ok, _other} ->
            {:halt,
             refuse(
               file,
               lines,
               path ++ [dep],
               "is not `[raise: :manual]`, `[raise: :after_green_main]` or " <>
                 "`[raise: :after_main]`"
             )}

          error ->
            {:halt, error}
        end
      end)
    end
  end

  defp pins_declared(repos, file, lines) do
    missing =
      for {name, repo} <- Enum.sort(repos),
          dep <- Enum.sort(Map.keys(repo.pins)),
          not Map.has_key?(repos, dep),
          do: {name, dep}

    case missing do
      [] ->
        :ok

      [{name, dep} | _] ->
        refuse(file, lines, ["repos", name, "pins", dep], "pins #{dep}, which is not declared")
    end
  end

  defp steward(nil, _path, _file, _lines), do: :ok

  defp steward(entries, path, file, lines) when is_list(entries) do
    entries
    |> Enum.with_index()
    |> Enum.reduce_while(:ok, fn {entry, i}, :ok ->
      entry_path = path ++ [Integer.to_string(i)]

      case pairs(entry, entry_path, file, lines) do
        {:ok, keys} ->
          if Keyword.has_key?(keys, :repo),
            do:
              {:halt,
               refuse(
                 file,
                 lines,
                 entry_path ++ ["repo"],
                 "is the repository's own; leave it out"
               )},
            else: {:cont, :ok}

        error ->
          {:halt, error}
      end
    end)
  end

  defp steward(_entries, path, file, lines),
    do: refuse(file, lines, path, "is not a list of policy entries")

  defp derive(repos, hosts) do
    consumers =
      Enum.reduce(repos, %{}, fn {name, repo}, acc ->
        Enum.reduce(
          Map.keys(repo.pins),
          acc,
          &Map.update(&2, &1, [name], fn names -> [name | names] end)
        )
      end)

    Map.new(repos, fn {name, repo} ->
      mirror =
        case hosts[repo.host] do
          nil -> nil
          host -> "#{host.user}@#{host.address}:#{host.mirror_root}/#{name}.git"
        end

      {name,
       Map.merge(repo, %{mirror_url: mirror, consumers: Enum.sort(Map.get(consumers, name, []))})}
    end)
  end

  defp each(named, path, file, lines, fun) do
    Enum.reduce_while(named, {:ok, %{}}, fn {name, value}, {:ok, acc} ->
      with {:ok, keys} <- pairs(value, path ++ [name], file, lines),
           {:ok, entry} <- fun.(name, keys, file, lines) do
        {:cont, {:ok, Map.put(acc, name, entry)}}
      else
        error -> {:halt, error}
      end
    end)
  end

  # A map or keyword list of names (atoms or strings) to values, keyed by string.
  defp named(value, path, file, lines) when is_map(value) or is_list(value) do
    path = Enum.map(path, &to_string/1)

    Enum.reduce_while(value, {:ok, %{}}, fn
      {name, entry}, {:ok, acc} when is_atom(name) or is_binary(name) ->
        {:cont, {:ok, Map.put(acc, to_string(name), entry)}}

      _other, _acc ->
        {:halt, refuse(file, lines, path, "is not a map of names")}
    end)
  end

  defp named(_value, path, file, lines),
    do: refuse(file, lines, Enum.map(path, &to_string/1), "is not a map of names")

  # A keyword list, or a map with atom keys, as a keyword list.
  defp pairs(value, path, file, lines) when is_map(value) do
    if Enum.all?(Map.keys(value), &is_atom/1),
      do: {:ok, Enum.sort(Map.to_list(value))},
      else: refuse(file, lines, path, "is not a keyword list")
  end

  defp pairs(value, path, file, lines) when is_list(value) do
    if Keyword.keyword?(value),
      do: {:ok, value},
      else: refuse(file, lines, path, "is not a keyword list")
  end

  defp pairs(_value, path, file, lines), do: refuse(file, lines, path, "is not a keyword list")

  defp known(keys, allowed, path, file, lines) do
    case Enum.find(Keyword.keys(keys), &(&1 not in allowed)) do
      nil ->
        :ok

      key ->
        refuse(
          file,
          lines,
          path ++ [to_string(key)],
          "is not a key here (#{Enum.join(allowed, ", ")})"
        )
    end
  end

  defp required(keys, names, path, file, lines) do
    case Enum.find(names, &(not Keyword.has_key?(keys, &1))) do
      nil -> :ok
      key -> refuse(file, lines, path ++ [to_string(key)], "is missing")
    end
  end

  defp strings(keys, names, path, file, lines) do
    case Enum.find(names, &(Keyword.has_key?(keys, &1) and not is_binary(keys[&1]))) do
      nil -> :ok
      key -> refuse(file, lines, path ++ [to_string(key)], "is not a string")
    end
  end

  defp sub(keys, key, schema, path, file, lines) do
    case Keyword.fetch(keys, key) do
      :error ->
        :ok

      {:ok, value} ->
        path = path ++ [to_string(key)]

        with {:ok, sub} <- pairs(value, path, file, lines),
             :ok <- known(sub, Keyword.keys(schema), path, file, lines) do
          case Enum.find(sub, fn {name, v} -> not type?(v, schema[name]) end) do
            nil -> :ok
            {name, _v} -> refuse(file, lines, path ++ [to_string(name)], "is not #{schema[name]}")
          end
        end
    end
  end

  defp type?(value, :string), do: is_binary(value)
  defp type?(value, :integer), do: is_integer(value)
  defp type?(_value, :any), do: true

  defp refuse(file, lines, path, why) do
    key = Enum.join(path, ".")
    {:error, "#{file}:#{nearest(lines, path)}: #{key} #{why}"}
  end

  defp nearest(_lines, []), do: 1

  defp nearest(lines, path) do
    case lines do
      %{^path => line} when is_integer(line) -> line
      _ -> nearest(lines, Enum.drop(path, -1))
    end
  end
end
