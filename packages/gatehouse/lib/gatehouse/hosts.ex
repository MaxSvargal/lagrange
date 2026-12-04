defmodule Gatehouse.Hosts do
  @moduledoc """
  The person's loop hosts file (`coding-loop/FR-404`):
  `$XDG_CONFIG_HOME/lagrange/hosts.json` (else `~/.config/lagrange/`),
  keyed by the product's origin URL or, with no origin, its real root path,
  and `LAGRANGE_HOSTS=name=ssh:dir,...` for one process. `target/3`
  resolves a `host:` setting of `.gatehouse.exs` to its SSH target
  (`coding-loop/FR-703`).
  """

  @type host :: %{required(String.t()) => term()}

  @doc "The hosts file `env` names."
  @spec file(map()) :: Path.t()
  def file(env) do
    base = env["XDG_CONFIG_HOME"] || Path.join(env["HOME"] || System.user_home!(), ".config")
    Path.join([base, "lagrange", "hosts.json"])
  end

  @doc "The hosts of the product at `root`."
  @spec list(Path.t(), map()) :: [host()]
  def list(root, env \\ env()) do
    case env["LAGRANGE_HOSTS"] do
      value when value not in [nil, ""] -> parse(value)
      _ -> Map.get(read(file(env))["products"], key(root), [])
    end
  end

  @doc "The key of the product at `root` in the hosts file."
  @spec key(Path.t()) :: String.t()
  def key(root) do
    case System.cmd("git", ["-C", root, "remote", "get-url", "origin"], stderr_to_stdout: true) do
      {url, 0} -> String.trim(url)
      _ -> real(root)
    end
  end

  @doc "The hosts file at `path`, empty when it is missing or unreadable."
  @spec read(Path.t()) :: map()
  def read(path) do
    with {:ok, body} <- File.read(path),
         {:ok, %{"products" => %{}} = data} <- JSON.decode(body) do
      data
    else
      _ -> %{"products" => %{}}
    end
  end

  @doc """
  The SSH target of the host named `value`, or `{:unknown, line}` naming
  the `hosts add` command that records it; the caller then uses `value` as
  written, an SSH alias of its own.
  """
  @spec target(Path.t(), String.t(), map()) :: {:ok, String.t()} | {:unknown, String.t()}
  def target(root, value, env \\ env()) do
    case Enum.find(list(root, env), &(&1["name"] == value)) do
      %{"ssh" => ssh} ->
        {:ok, ssh}

      nil ->
        {:unknown,
         "host #{value} is not in #{file(env)}, so it is used as an SSH target as written; " <>
           "record it with `mix lagrange.loop hosts add #{value} SSH_TARGET --dir PATH`"}
    end
  end

  @doc "Whether a `host:` value is an address rather than a name: it holds an `@`, an IP address or a `:port`."
  @spec address?(String.t()) :: boolean()
  def address?(value),
    do:
      Regex.match?(~r/@|^\d{1,3}(\.\d{1,3}){3}$|^\[?[0-9a-fA-F:]*:[0-9a-fA-F:]+\]?$|:\d+$/, value)

  defp env,
    do: Map.new(~w(XDG_CONFIG_HOME HOME LAGRANGE_HOSTS), &{&1, Gatehouse.Config.env(&1)})

  defp parse(value) do
    value
    |> String.split(",", trim: true)
    |> Enum.with_index()
    |> Enum.map(fn {item, index} ->
      [name, rest] = String.split(item, "=", parts: 2)
      [ssh, dir] = String.split(rest, ":", parts: 2)
      %{"name" => name, "ssh" => ssh, "dir" => dir, "default" => index == 0}
    end)
  end

  defp real(root) do
    case System.cmd("pwd", ["-P"], cd: root) do
      {path, 0} -> String.trim(path)
      _ -> Path.expand(root)
    end
  end
end
