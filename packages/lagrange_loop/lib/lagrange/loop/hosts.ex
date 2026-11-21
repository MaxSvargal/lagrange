defmodule Lagrange.Loop.Hosts do
  @moduledoc """
  The loop hosts of a product: a person's setting in
  `$XDG_CONFIG_HOME/lagrange/hosts.json` (else `~/.config/lagrange/`),
  keyed by the product's origin URL or, with no origin, its root path, and
  overridden for one process by `LAGRANGE_HOSTS=name=ssh:dir,...`.
  `check/3` asks each host over one read-only ssh command what it can do
  (`coding-loop/FR-404`).
  """

  alias Lagrange.Loop.Config

  @clis ~w(claude codex cursor-agent)
  @install "mix lagrange.host.playbook"

  @type host :: %{required(String.t()) => term()}

  @doc "The hosts file `env` names."
  @spec file(map()) :: Path.t()
  def file(env) do
    base = env["XDG_CONFIG_HOME"] || Path.join(env["HOME"] || System.user_home!(), ".config")
    Path.join([base, "lagrange", "hosts.json"])
  end

  defp key(root) do
    case System.cmd("git", ["-C", root, "remote", "get-url", "origin"], stderr_to_stdout: true) do
      {url, 0} -> String.trim(url)
      _ -> real(root)
    end
  end

  @doc "The hosts of the product at `root`; `env:` defaults to the process environment."
  @spec list(Path.t(), keyword()) :: [host()]
  def list(root, opts \\ []) do
    env = env(opts)

    case env["LAGRANGE_HOSTS"] do
      value when value not in [nil, ""] -> parse(value)
      _ -> Map.get(read(file(env))["products"], key(root), [])
    end
  end

  @doc "Records host `name` for the product at `root`; a target holding a password is refused."
  @spec add(Path.t(), String.t(), String.t(), String.t(), keyword()) :: :ok | {:error, String.t()}
  def add(root, name, ssh, dir, opts \\ []) do
    if secret?(ssh) do
      {:error,
       "hosts add: #{name}'s ssh target holds a password; nothing was written. " <>
         "Use an SSH key or an alias of your SSH config (~/.ssh/config)"}
    else
      default = Keyword.get(opts, :default, false)
      entry = %{"name" => name, "ssh" => ssh, "dir" => dir, "default" => default}

      update(root, opts, fn hosts ->
        hosts = Enum.reject(hosts, &(&1["name"] == name))
        hosts = if default, do: Enum.map(hosts, &Map.put(&1, "default", false)), else: hosts
        {:ok, hosts ++ [entry]}
      end)
    end
  end

  @doc "Drops host `name` of the product at `root`."
  @spec remove(Path.t(), String.t(), keyword()) :: :ok | {:error, String.t()}
  def remove(root, name, opts \\ []) do
    update(root, opts, fn hosts ->
      case Enum.split_with(hosts, &(&1["name"] == name)) do
        {[], _} -> {:error, "hosts remove: no host #{name} for this product"}
        {_, rest} -> {:ok, rest}
      end
    end)
  end

  @doc """
  Each host's state: `ready` with its probe, `no_loop` naming the install,
  `unreachable` or `denied` with the ssh error's first line. `host_cmd:`
  replaces `System.cmd/3`, a `(command, args) -> {output, status}`.
  """
  @spec check(Path.t(), String.t() | nil, keyword()) :: [host()]
  def check(root, name \\ nil, opts \\ []) do
    cmd = Keyword.get(opts, :host_cmd, &System.cmd(&1, &2, stderr_to_stdout: true))

    for host <- list(root, opts), name in [nil, host["name"]] do
      line = "cd #{shell(host["dir"])} && mix lagrange.loop hosts probe"
      args = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host["ssh"], line]
      Map.merge(host, state(cmd.("ssh", args)))
    end
  end

  @doc "What this machine offers the loop at `root`: versions, service, seats and staging."
  @spec probe(Path.t(), map()) :: map()
  def probe(root, profile_block) do
    %{
      "lagrange" => to_string(Application.spec(:lagrange_loop, :vsn)),
      "clis" => Map.new(@clis, &{&1, version(&1)}),
      "service" => profile_block["service"],
      "seats" => Gatehouse.HeavyRun.count(),
      "staging" => Config.load(root)[:staging][:host]
    }
  end

  defp state({out, 0}) do
    case out |> String.split("\n", trim: true) |> List.last() |> decode() do
      %{} = probe -> %{"state" => "ready", "probe" => probe}
      nil -> %{"state" => "no_loop", "detail" => first(out), "install" => @install}
    end
  end

  defp state({out, 255}) do
    if out =~ "Permission denied",
      do: %{"state" => "denied", "detail" => first(out)},
      else: %{"state" => "unreachable", "detail" => first(out)}
  end

  defp state({out, _}), do: %{"state" => "no_loop", "detail" => first(out), "install" => @install}

  defp decode(nil), do: nil

  defp decode(line) do
    case JSON.decode(line) do
      {:ok, %{} = map} -> map
      _ -> nil
    end
  end

  defp first(out), do: out |> String.split("\n", trim: true) |> List.first("")

  defp version(cli) do
    with path when is_binary(path) <- System.find_executable(cli),
         {out, 0} <- System.cmd(path, ["--version"], stderr_to_stdout: true) do
      first(out)
    else
      _ -> nil
    end
  end

  defp secret?(ssh), do: Regex.match?(~r/^[^@\/]*:[^@]*@/, ssh)

  defp update(root, opts, fun) do
    path = file(env(opts))
    data = read(path)
    key = key(root)

    with {:ok, hosts} <- fun.(Map.get(data["products"], key, [])) do
      products =
        if hosts == [],
          do: Map.delete(data["products"], key),
          else: Map.put(data["products"], key, hosts)

      File.mkdir_p!(Path.dirname(path))
      File.write!(path, JSON.encode!(Map.put(data, "products", products)) <> "\n")
    end
  end

  defp read(path) do
    with {:ok, body} <- File.read(path),
         {:ok, %{"products" => %{}} = data} <- JSON.decode(body) do
      data
    else
      _ -> %{"products" => %{}}
    end
  end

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

  defp env(opts), do: Keyword.get_lazy(opts, :env, &Lagrange.Env.all/0)

  defp real(root) do
    case System.cmd("pwd", ["-P"], cd: root) do
      {path, 0} -> String.trim(path)
      _ -> Path.expand(root)
    end
  end

  defp shell(value), do: "'" <> String.replace(value, "'", "'\\''") <> "'"
end
