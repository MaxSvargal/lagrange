defmodule LagrangeTestKit.ObjectStore do
  @moduledoc """
  The object store a suite writes to (`testing/FR-086`). A suite that names
  one (`LAGRANGE_OBJECTS_ENDPOINT`) or finds the development store on its
  default port uses it. A machine with neither gets the `lagrange-test-garage`
  container, as it gets `lagrange-test-pg` for PostgreSQL: the image the
  framework's `services.env` pins, its data on tmpfs, a single-node layout,
  a key and admin token of its own, on ports Docker picks. The container
  stays up for the next run; `docker rm -f lagrange-test-garage` removes it.
  """
  @moduledoc tier: :internal

  @name "lagrange-test-garage"
  @default_port 9002
  @token "lagrange-test-admin-token"
  @key {"GK0a1b2c3d4e5f60718293a4b5",
        "0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9"}
  @ready_ms 30_000

  @doc """
  `env` naming the store a run uses: as it is when it names one or the
  development store answers, else with the container's S3 and admin endpoints.
  Never raises; with no Docker the env comes back unchanged and the bucket
  step warns and falls back as before.
  """
  @spec env(map()) :: map()
  def env(env) do
    case plan(env, reachable?("127.0.0.1", @default_port), docker?()) do
      :as_is -> env
      :container -> container(env)
    end
  end

  @doc "What a run does for its store: `:as_is` or `:container`."
  @spec plan(map(), boolean(), boolean()) :: :as_is | :container
  def plan(env, default_answers?, docker?) do
    cond do
      env["LAGRANGE_OBJECTS_ENDPOINT"] not in [nil, ""] -> :as_is
      default_answers? -> :as_is
      docker? -> :container
      true -> :as_is
    end
  end

  @doc "The container's `garage.toml`."
  @spec config(String.t()) :: String.t()
  def config(rpc_secret) do
    """
    metadata_dir = "/var/lib/garage/meta"
    data_dir = "/var/lib/garage/data"
    db_engine = "sqlite"
    replication_factor = 1
    rpc_bind_addr = "127.0.0.1:3901"
    rpc_secret = "#{rpc_secret}"

    [s3_api]
    s3_region = "garage"
    api_bind_addr = "0.0.0.0:3900"

    [admin]
    api_bind_addr = "0.0.0.0:3903"
    admin_token = "#{@token}"
    """
  end

  @doc "`env` with the endpoints of the container `name`, started if need be; `env` as it is when that fails."
  @spec container(map(), String.t()) :: map()
  def container(env, name \\ @name) do
    with {:ok, _} <- ensure_container(name),
         :ok <- ensure_network(name),
         {:ok, s3} <- port(name, "3900/tcp"),
         {:ok, admin} <- port(name, "3903/tcp"),
         :ok <- ready(name, admin) do
      env
      |> Map.put("LAGRANGE_OBJECTS_ENDPOINT", "http://127.0.0.1:#{s3}")
      |> Map.put("LAGRANGE_OBJECTS_ADMIN_ENDPOINT", "http://127.0.0.1:#{admin}")
      |> Map.put("LAGRANGE_OBJECTS_ADMIN_TOKEN", @token)
      |> Map.put("LAGRANGE_OBJECTS_ACCESS_KEY_ID", elem(@key, 0))
      |> Map.put("LAGRANGE_OBJECTS_SECRET_ACCESS_KEY", elem(@key, 1))
    else
      {:error, reason} ->
        IO.puts(:stderr, "warning: no test object store (#{reason})")
        env
    end
  end

  defp ensure_container(name) do
    case docker(["inspect", "--format", "{{.State.Running}}", name]) do
      {:ok, "true\n"} ->
        {:ok, :running}

      {:ok, _stopped} ->
        with {:ok, _} <- docker(["start", name]), do: {:ok, :started}

      {:error, _absent} ->
        create(name)
    end
  end

  # ⚠️ A daemon restart can bring the container back running with no network, and so with no port.
  defp ensure_network(name) do
    with {:error, _no_port} <- port(name, "3900/tcp") do
      _ = docker(["network", "connect", "bridge", name])
    end

    :ok
  end

  defp create(name) do
    image = LagrangeTestKit.ServicePin.read()["LAGRANGE_GARAGE_IMAGE"]
    if is_nil(image), do: throw({:error, "no LAGRANGE_GARAGE_IMAGE in services.env"})
    file = Path.join(System.tmp_dir!(), "garage-#{System.pid()}.toml")
    File.write!(file, config(Base.encode16(:crypto.strong_rand_bytes(32), case: :lower)))

    try do
      args = ["create", "--name", name, "--tmpfs", "/var/lib/garage"]

      args =
        args ++ ["-p", "127.0.0.1::3900", "-p", "127.0.0.1::3903", image]

      # ⚠️ A parallel run may have created it between the inspect and now: that is fine.
      _ = docker(args)
      _ = docker(["cp", file, "#{name}:/etc/garage.toml"])
      with {:ok, _} <- docker(["start", name]), do: {:ok, :created}
    after
      File.rm(file)
    end
  catch
    {:error, _} = error -> error
  end

  defp port(name, container_port) do
    with {:ok, out} <- docker(["port", name, container_port]),
         [_, port] <- Regex.run(~r/127\.0\.0\.1:(\d+)/, out) do
      {:ok, String.to_integer(port)}
    else
      _ -> {:error, "no port for #{container_port}"}
    end
  end

  # ⚠️ The node has a role once the layout applied; two runs applying at once is harmless.
  defp ready(name, admin_port) do
    deadline = System.monotonic_time(:millisecond) + @ready_ms
    wait(name, admin_port, deadline)
  end

  defp wait(name, admin_port, deadline) do
    cond do
      healthy?(admin_port) ->
        import_key(name)

      System.monotonic_time(:millisecond) > deadline ->
        {:error, "the container did not become healthy"}

      true ->
        _ = lay_out(name)
        Process.sleep(300)
        wait(name, admin_port, deadline)
    end
  end

  defp lay_out(name) do
    with {:ok, status} <- docker(["exec", name, "/garage", "status"]),
         [_, id] <- Regex.run(~r/^([0-9a-f]{16})\s.*NO ROLE/m, status),
         {:ok, _} <-
           docker(["exec", name, "/garage", "layout", "assign", "-z", "dc1", "-c", "1G", id]) do
      docker(["exec", name, "/garage", "layout", "apply", "--version", "1"])
    end
  end

  defp import_key(name) do
    {id, secret} = @key

    with {:error, _unknown} <- docker(["exec", name, "/garage", "key", "info", id]),
         {:error, out} <-
           docker([
             "exec",
             name,
             "/garage",
             "key",
             "import",
             "--yes",
             "-n",
             "lagrange-test",
             id,
             secret
           ]) do
      {:error, "key import: #{out}"}
    else
      {:ok, _} -> :ok
    end
  end

  defp healthy?(admin_port) do
    {:ok, _} = Application.ensure_all_started([:inets])
    headers = [{~c"authorization", String.to_charlist("Bearer " <> @token)}]
    url = String.to_charlist("http://127.0.0.1:#{admin_port}/v2/GetClusterHealth")

    case :httpc.request(:get, {url, headers}, [timeout: 2_000, connect_timeout: 2_000], []) do
      {:ok, {{_, 200, _}, _, body}} -> to_string(body) =~ ~r/"status"\s*:\s*"healthy"/
      _ -> false
    end
  end

  defp reachable?(host, port) do
    case :gen_tcp.connect(String.to_charlist(host), port, [], 300) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        true

      {:error, _} ->
        false
    end
  end

  defp docker? do
    System.find_executable("docker") != nil and
      match?({:ok, _}, docker(["info", "--format", "{{.ServerVersion}}"]))
  end

  defp docker(args) do
    case System.cmd("docker", args, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, _} -> {:error, out}
    end
  end
end
