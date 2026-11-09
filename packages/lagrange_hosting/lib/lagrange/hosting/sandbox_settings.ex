defmodule Lagrange.Hosting.SandboxSettings do
  @moduledoc """
  The sandbox library's settings as the host's environment names them
  (`platform/FR-133/S6`): the parses behind the sandbox rows of
  `Lagrange.Hosting.Extension.config_keys/0`, so a product's runtime writes
  no line under the library's keys.

  The Beam mechanism's read-only binds and its environment are the union of
  what four variables name, so their rows sit on `LAGRANGE_SANDBOX_MECHANISMS`
  and read the others here.
  """

  @alternatives "/etc/alternatives"
  @bundlers [{"esbuild", "MIX_ESBUILD_PATH"}, {"tailwind", "MIX_TAILWIND_PATH"}]

  @doc """
  The registry `LAGRANGE_SANDBOX_MECHANISMS` names: `beam` runs the `:elixir`
  stack in process, or on the gateway once a socket is configured; `docker`
  runs a `:docker` stack, never `:elixir`, so a BEAM stack cannot come up as
  a container image. Anything else registers nothing.
  """
  @spec mechanisms(String.t()) :: %{atom() => :beam | :docker}
  def mechanisms("beam"), do: %{elixir: :beam}
  def mechanisms("docker"), do: %{docker: :docker}
  def mechanisms(_other), do: %{}

  @doc """
  The gateway socket path when it is a socket on this host, else `nil`, so a
  stale name registers no client. A `docker` host runs no `:elixir` stack, so
  it ignores the socket.
  """
  @spec socket(String.t()) :: String.t() | nil
  def socket(path) do
    with false <- Lagrange.Env.get("LAGRANGE_SANDBOX_MECHANISMS") == "docker",
         {:ok, %File.Stat{type: :other}} <- File.lstat(path) do
      path
    else
      _no_client -> nil
    end
  end

  @doc "Each toolchain root's `bin`, in order, ahead of the system path."
  @spec exec_path(String.t()) :: [String.t()]
  def exec_path(toolchain), do: Enum.map(roots(toolchain), &Path.join(&1, "bin"))

  @doc """
  The host directories bound read-only into every Beam sandbox: the tenant
  database's socket directory, the toolchain roots, the prewarm set, the
  browser root with `/etc/fonts`, and `/etc/alternatives` where Debian
  resolves `cc`. `nil` when nothing is named.
  """
  @spec extra_ro_binds(String.t()) :: [String.t()] | nil
  def extra_ro_binds(_mechanisms) do
    case sources() do
      [] -> nil
      sources -> sources ++ Enum.filter([@alternatives], &File.dir?/1)
    end
  end

  @doc """
  The environment the toolchain needs inside a Beam sandbox: a UTF-8 locale,
  `MIX_HOME` at the root holding `.mix`, and the prewarm set's bundlers.
  `nil` when nothing is bound.
  """
  @spec exec_env(String.t()) :: [{String.t(), String.t()}] | nil
  def exec_env(_mechanisms) do
    if sources() == [], do: nil, else: [{"LANG", "C.UTF-8"}] ++ mix_home() ++ bundlers()
  end

  defp sources do
    tenant_socket_dir() ++ roots(toolchain()) ++ prewarm() ++ browser()
  end

  defp tenant_socket_dir,
    do: Enum.filter(present("LAGRANGE_TENANT_DB_HOST"), &(Path.type(&1) == :absolute))

  defp toolchain, do: Lagrange.Env.get("LAGRANGE_SANDBOX_TOOLCHAIN", "")

  defp roots(toolchain), do: String.split(toolchain, ":", trim: true)

  defp prewarm, do: present("LAGRANGE_SANDBOX_PREWARM")

  defp browser do
    case present("LAGRANGE_BROWSER_ROOT") do
      [] -> []
      [root] -> [root, "/etc/fonts"]
    end
  end

  defp present(variable) do
    case Lagrange.Env.get(variable, "") do
      "" -> []
      directory -> [directory]
    end
  end

  defp mix_home do
    case Enum.find(roots(toolchain()), &File.dir?(Path.join(&1, ".mix"))) do
      nil -> []
      root -> [{"MIX_HOME", Path.join(root, ".mix")}]
    end
  end

  defp bundlers do
    for directory <- prewarm(),
        {name, variable} <- @bundlers,
        path = Path.join([directory, "bin", name]),
        File.regular?(path),
        do: {variable, path}
  end
end
