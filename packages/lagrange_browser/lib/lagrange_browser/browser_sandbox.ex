defmodule LagrangeBrowser.BrowserSandbox do
  @moduledoc """
  Headless Chromium in a sandbox with no network, shared by everything that
  opens a design document on the platform's behalf: the template recorder
  and the render engine (`LagrangeBrowser.Render.Browser`).

  ## Two hosts, one script

  Development runs the browser in the Docker image below. A host that names a
  browser root instead runs it in an
  `ExSandbox.Mechanism.Beam` sandbox: bwrap over the host's `/usr`, with the
  root and `/etc/fonts` bound read-only and no network namespace at all. The
  scripts are the same files either way; `node/2` names where each host finds
  them.

  A design document is model output that runs scripts, so it is never opened
  on the host. `open/2` provisions a sandbox over a host directory; `exec/3`
  runs one command in it; `close/2` destroys it and removes the directory.
  What runs inside is the caller's business (`record.mjs`, `render.mjs`).

  ## Configuration

  A browser run needs no tenant environment, so the mechanism is called
  directly, with an owner of the caller's choosing and the settings under
  `config :lagrange_browser, LagrangeBrowser.BrowserSandbox`:

  * `:host_root`: the browser root, or none for the Docker image.
  * `:limits`: `%{cpu_limit:, disk_quota_mb:}` for each sandbox.
  * `:memory_limit_mb`: the browser's own memory cap, 3,072 MB unless set.
  * `:admission`: a module whose `admit(mechanism, sandbox)` answers
    `{:ok, holder}` once the host has room for the sandbox's cap, and whose
    `discharge(holder)` gives the room back. None admits every run. A run
    opened with `:admission_wait_ms` calls `admit(mechanism, sandbox,
    wait_ms: ms)` instead, waiting at most that long for room.

  The sandbox names no `service_port`, so it gets no network at all. Anything
  the document loads has to be on disk already: the recorder inlines its
  Tailwind build, the render engine prefetches and fulfils requests from the
  directory.

  ## The image

  One image for both callers, tagged with the digest of every file it is
  built from, and built by `open/2` when absent. The first run on a host
  waits for the build. An edit to either script makes a new tag, so both
  callers move to it together.
  """
  @moduledoc tier: :public

  require Logger

  alias LagrangeBrowser.{EgressBridge, EgressProxy}
  alias ExSandbox.Mechanism.Docker

  @root Path.expand("../../priv", __DIR__)
  @dockerfile "Dockerfile"
  @context "template-recorder"
  @repository "lagrange-template-recorder"

  @script_names Path.join([@root, @context, "*.mjs"])
                |> Path.wildcard()
                |> Enum.map(&Path.basename/1)
                |> Enum.reject(&String.ends_with?(&1, ".test.mjs"))
                |> Enum.sort()

  @bake_inputs [
                 @dockerfile,
                 "#{@context}/package.json" | Enum.map(@script_names, &"#{@context}/#{&1}")
               ]
               |> Enum.map(&Path.join(@root, &1))

  @external_resource Path.join(@root, @context)

  for input <- @bake_inputs do
    @external_resource input
  end

  @bake_digest @bake_inputs
               |> Enum.map_join(fn input ->
                 case File.read(input) do
                   {:ok, contents} -> contents
                   {:error, _} -> ""
                 end
               end)
               |> then(&:crypto.hash(:sha256, &1))
               |> Base.encode16(case: :lower)
               |> binary_part(0, 12)

  @scripts for name <- @script_names,
               into: %{},
               do: {name, File.read!(Path.join([@root, @context, name]))}

  # Inside the run directory, which the sandbox sees as `/workspace`.
  @runner ".runner"
  @egress_socket ".egress.sock"
  # The sandbox loopback port a Docker run's relay listens on.
  @relay_port 8118
  @memory_limit_mb 3072

  @type egress :: %{proxy: pid(), path: String.t(), bridge: pid() | nil, spec: String.t()}
  @type session :: %{
          required(:mechanism) => module(),
          required(:sandbox) => ExSandbox.Sandbox.t(),
          required(:dir) => String.t(),
          optional(:admission) => term(),
          optional(:egress) => egress()
        }

  @doc """
  The browser root this host runs Chromium from outside Docker, or `nil` for
  the Docker image.
  """
  @spec host_root() :: String.t() | nil
  def host_root, do: settings()[:host_root]

  @doc """
  The command that runs one of the scripts (`record.mjs`, `render.mjs`) with
  `args`, where this host's sandbox finds node, the script and the browser.
  """
  @spec node(String.t(), [String.t()]) :: {String.t(), [String.t()]}
  def node(script, args) when is_map_key(@scripts, script) do
    case host_root() do
      nil ->
        {"node", ["/opt/recorder/#{script}" | args]}

      # `env`, not the mechanism's `:env` option: that one REPLACES the
      # sandbox's default environment, and with it the PATH that finds node.
      root ->
        {"env",
         [
           "PLAYWRIGHT_BROWSERS_PATH=#{Path.join(root, "ms-playwright")}",
           # A Beam sandbox has no /tmp, and Chromium will not start without
           # somewhere to write.
           "TMPDIR=/workspace/#{@runner}/tmp",
           "node",
           "/workspace/#{@runner}/#{script}" | args
         ]}
    end
  end

  @doc "The digest-tagged browser image."
  @spec image() :: String.t()
  def image, do: "#{@repository}:#{@bake_digest}"

  @doc """
  Whether a Docker daemon answers on this host, right now.

  Asks the daemon, not the `PATH`: Docker Desktop can leave its client
  installed with the VM stopped. `find_executable/1` runs first, since a
  missing binary makes `System.cmd/3` raise rather than answer.
  """
  @spec available?() :: boolean()
  def available? do
    case host_root() do
      nil -> not is_nil(System.find_executable("docker")) and Docker.runtime_available?()
      root -> installed?(root)
    end
  end

  defp installed?(root), do: File.dir?(Path.join([root, "node_modules", "playwright"]))

  @doc """
  A fresh host directory for one run, writable by the image's own user.

  The image runs as `pwuser`, whose uid is not this process's; the directory is
  private to this run and removed by `close/2`.
  """
  @spec workspace(String.t()) :: String.t()
  def workspace(prefix) do
    dir = Path.join(System.tmp_dir!(), "#{prefix}-#{unique_id()}")
    File.mkdir_p!(dir)
    File.chmod!(dir, 0o777)
    dir
  end

  @doc """
  Builds the image if absent, then provisions and starts a sandbox over `dir`.

  Options: `:mechanism` (default `ExSandbox.Mechanism.Docker`, or
  `ExSandbox.Mechanism.Beam` on a host with a browser root), `:run` (the
  `System.cmd/3` stand-in the image check uses), `:owner_ref`, `:admission`
  (over the setting of that name), `:admission_wait_ms`, and `:egress`.

  ## `:egress`, the guarded way out

  Given (a keyword list of `LagrangeBrowser.EgressProxy`'s options, with
  `:destination` at least), the run gets its own egress proxy on a Unix
  socket, and `egress/1` names what `relay.mjs` reads to reach it. The
  sandbox still has no network interface:

  * a Beam sandbox finds the socket in its workspace, bound with it;
  * a Docker sandbox cannot connect to a host socket through Docker Desktop's
    VM, so `LagrangeBrowser.EgressBridge` carries the relay's
    connections over a `docker exec -i`, and the relay is already listening
    on the sandbox's loopback when `open/2` returns.
  """
  @spec open(String.t(), keyword()) :: {:ok, session()} | {:error, term()}
  def open(dir, opts) do
    mechanism = Keyword.get(opts, :mechanism, default_mechanism())
    admission = Keyword.get(opts, :admission, settings()[:admission])

    with :ok <- ensure_image(Keyword.get(opts, :run, &System.cmd/3)),
         :ok <- stage_runner(dir),
         {:ok, sandbox, holder} <-
           provision(mechanism, dir, Keyword.fetch!(opts, :owner_ref), admission, opts) do
      session = %{
        mechanism: mechanism,
        sandbox: sandbox,
        dir: dir,
        admission: {admission, holder}
      }

      case Keyword.fetch(opts, :egress) do
        :error -> {:ok, session}
        {:ok, egress_opts} -> open_egress(session, egress_opts)
      end
    end
  end

  @doc """
  What the run's scripts pass to `relay.mjs`'s `proxyServer/1` as `--egress`:
  `unix:/workspace/.egress.sock` in a Beam sandbox, `127.0.0.1:<port>` in a
  Docker one. `nil` for a session opened without `:egress`.
  """
  @spec egress(session()) :: String.t() | nil
  def egress(%{egress: %{spec: spec}}), do: spec
  def egress(_session), do: nil

  defp open_egress(session, egress_opts) do
    path = egress_path(session)
    {:ok, proxy} = EgressProxy.start_link([path: path] ++ egress_opts)

    case bridge(session, path) do
      {:ok, bridge, spec} ->
        {:ok, Map.put(session, :egress, %{proxy: proxy, path: path, bridge: bridge, spec: spec})}

      {:error, reason} ->
        EgressProxy.stop(proxy, path)
        close(session, "browser sandbox")
        {:error, reason}
    end
  end

  # A Unix socket path is at most 104 bytes on macOS, and a workspace under
  # `System.tmp_dir!/0` there is longer. Only a Beam sandbox needs the socket
  # inside its workspace; Docker's bridge dials it from the host.
  # Random bytes, not `System.unique_integer/1`: that is unique within one BEAM
  # only, and `EgressProxy` removes a socket already at its path, so a
  # restarted node could take a running capture's socket.
  defp egress_path(%{mechanism: Docker}),
    do: "/tmp/lagrange-egress-#{unique_id()}.sock"

  defp egress_path(%{dir: dir}), do: Path.join(dir, @egress_socket)

  defp bridge(%{mechanism: Docker, sandbox: sandbox}, path) do
    {"node", args} = node("relay.mjs", ["stdio", to_string(@relay_port)])
    command = {"docker", ["exec", "-i", sandbox.mechanism_ref, "node" | args]}

    with {:ok, bridge} <- EgressBridge.start_link(command, path) do
      {:ok, bridge, "127.0.0.1:#{@relay_port}"}
    end
  end

  defp bridge(_session, _path), do: {:ok, nil, "unix:/workspace/#{@egress_socket}"}

  @doc "Runs one command in the sandbox; `:ok` only on exit status 0."
  @spec exec(session(), {String.t(), [String.t()]}, pos_integer()) :: :ok | {:error, term()}
  def exec(session, command, timeout) do
    case ExSandbox.execute(session.mechanism, session.sandbox, command, timeout: timeout) do
      {:ok, %{exit_status: 0}} ->
        :ok

      {:ok, %{exit_status: status, stderr: stderr}} ->
        {:error, {elem(command, 0), status, String.slice(stderr, -1000, 1000)}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc "Destroys the sandbox and removes its directory. `label` names the caller in the log."
  @spec close(session(), String.t()) :: :ok
  def close(%{mechanism: mechanism, sandbox: sandbox, dir: dir} = session, label) do
    case session do
      %{egress: egress} ->
        if egress.bridge, do: EgressBridge.stop(egress.bridge)
        EgressProxy.stop(egress.proxy, egress.path)

      _no_egress ->
        :ok
    end

    case ExSandbox.destroy(mechanism, sandbox) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("#{label}: destroy failed: #{inspect(reason)}")
    end

    discharge(Map.get(session, :admission, {nil, nil}))
    File.rm_rf(dir)
    :ok
  end

  @doc """
  Builds the image when this host lacks it. `open/2` calls it; a caller that
  must not wait for a build on its first run calls it ahead of time.
  """
  @spec ensure_image((String.t(), [String.t()], keyword() -> {String.t(), integer()})) ::
          :ok | {:error, term()}
  def ensure_image(run \\ &System.cmd/3) do
    case host_root() do
      nil -> ensure_docker_image(run)
      root -> if installed?(root), do: :ok, else: {:error, {:browser_absent, root}}
    end
  end

  # Captures run side by side, so runs that all find the image absent take
  # turns under one lock and each looks again inside it: the first builds,
  # the rest find what it built.
  defp ensure_docker_image(run) do
    if image_present?(run),
      do: :ok,
      else: :global.trans({{__MODULE__, image()}, self()}, fn -> build_docker_image(run) end)
  rescue
    error in ErlangError -> {:error, {:no_docker_on_this_host, Exception.message(error)}}
  end

  defp image_present?(run),
    do: match?({_, 0}, run.("docker", ["image", "inspect", image()], stderr_to_stdout: true))

  defp build_docker_image(run) do
    cond do
      image_present?(run) ->
        :ok

      not File.regular?(Path.join(@root, @dockerfile)) ->
        {:error,
         {:recorder_image_absent, image(), "no #{@dockerfile} on this host to build it from"}}

      true ->
        Logger.warning("browser sandbox: building #{image()}; runs wait for it")

        case run.("docker", ["build", "-f", @dockerfile, "-t", image(), @context],
               cd: @root,
               stderr_to_stdout: true
             ) do
          {_, 0} ->
            LagrangeBrowser.ImagePrune.superseded(image(), run)

          {output, status} ->
            {:error, {:recorder_image_build_failed, status, String.slice(output, -2000, 2000)}}
        end
    end
  end

  @doc """
  The mechanism a run opens on this host: Beam over a provisioned browser
  root, Docker everywhere else.
  """
  @spec default_mechanism() :: module()
  def default_mechanism,
    do: if(host_root(), do: ExSandbox.Mechanism.Beam, else: Docker)

  # The Docker image carries the scripts at /opt/recorder. A browser root
  # carries only the client and Chromium, so the scripts this release was
  # built with are written into the run, beside a link to the root's
  # node_modules that the root's read-only bind makes resolvable inside.
  defp stage_runner(dir) do
    case host_root() do
      nil ->
        :ok

      root ->
        runner = Path.join(dir, @runner)
        File.mkdir_p!(Path.join(runner, "tmp"))
        File.chmod!(Path.join(runner, "tmp"), 0o777)
        Enum.each(@scripts, fn {name, source} -> File.write!(Path.join(runner, name), source) end)
        File.ln_s(Path.join(root, "node_modules"), Path.join(runner, "node_modules"))
    end
  end

  defp provision(mechanism, dir, owner_ref, admission, opts) do
    limits = settings()[:limits] || %{}

    sandbox = %ExSandbox.Sandbox{
      id: unique_id(),
      owner_ref: owner_ref,
      template_ref: image(),
      cpu_limit: Map.get(limits, :cpu_limit),
      memory_limit_mb: settings()[:memory_limit_mb] || @memory_limit_mb,
      disk_quota_mb: Map.get(limits, :disk_quota_mb),
      workspace_path: dir,
      listed: false
    }

    with {:ok, holder} <- admit(admission, mechanism, sandbox, opts) do
      case start(mechanism, sandbox) do
        {:ok, started} ->
          {:ok, started, holder}

        {:error, reason} ->
          discharge({admission, holder})
          {:error, reason}
      end
    end
  end

  defp start(mechanism, sandbox) do
    with {:ok, provisioned} <- ExSandbox.provision(mechanism, sandbox) do
      case ExSandbox.start(mechanism, provisioned) do
        {:ok, started} ->
          {:ok, started}

        {:error, reason} ->
          _ = ExSandbox.destroy(mechanism, provisioned)
          {:error, reason}
      end
    end
  end

  defp admit(nil, _mechanism, _sandbox, _opts), do: {:ok, nil}

  defp admit(admission, mechanism, sandbox, opts) do
    case Keyword.fetch(opts, :admission_wait_ms) do
      {:ok, wait_ms} -> admission.admit(mechanism, sandbox, wait_ms: wait_ms)
      :error -> admission.admit(mechanism, sandbox)
    end
  end

  defp discharge({_admission, nil}), do: :ok
  defp discharge({admission, holder}), do: admission.discharge(holder)

  defp settings, do: Application.get_env(:lagrange_browser, __MODULE__, [])

  defp unique_id, do: :crypto.strong_rand_bytes(16) |> Base.encode16(case: :lower)
end
