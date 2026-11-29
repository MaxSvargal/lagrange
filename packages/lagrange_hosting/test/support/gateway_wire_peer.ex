defmodule Lagrange.Hosting.GatewayWireRecorder do
  @moduledoc """
  A mechanism that records each sandbox it receives in `:persistent_term`,
  so it answers the same in this VM and in a peer that loads its binary
  (`hosting/FR-002`). It names no ex_sandbox module but the behaviour.
  """
  @behaviour ExSandbox.Mechanism

  @key {__MODULE__, :received}

  @impl true
  def required_capabilities, do: []
  @impl true
  def constructed_capabilities, do: []
  @impl true
  def provision(sandbox),
    do: record(:provision, sandbox, {:ok, %{sandbox | mechanism_ref: "rec-" <> sandbox.id}})

  @impl true
  def start(sandbox), do: record(:start, sandbox, {:ok, sandbox})
  @impl true
  def stop(sandbox), do: record(:stop, sandbox, {:ok, sandbox})
  @impl true
  def destroy(sandbox), do: record(:destroy, sandbox, :ok)
  @impl true
  def status(sandbox), do: record(:status, sandbox, {:ok, :running})
  @impl true
  def list_running, do: {:ok, ["rec-a"]}
  @impl true
  def usage(_sandbox), do: {:ok, %{memory_mb: 1}}
  @impl true
  def execute(_sandbox, _command, _opts), do: {:error, {:could_not_run, :not_supported}}
  @impl true
  def address(_sandbox), do: {:ok, nil}
  @impl true
  def address(_sandbox, _port), do: {:ok, nil}
  @impl true
  def update_egress(sandbox, _allowed), do: {:ok, sandbox}

  @doc "The `{verb, sandbox}` pairs received since `reset/0`, oldest first."
  def received, do: :persistent_term.get(@key, [])

  def reset, do: :persistent_term.put(@key, [])

  defp record(verb, sandbox, answer) do
    :persistent_term.put(@key, received() ++ [{verb, sandbox}])
    answer
  end
end

defmodule Lagrange.Hosting.GatewayWirePeer do
  @moduledoc """
  An ex_sandbox ref a host may still run, compiled once into
  `_build/gateway_wire/<ref>/` and run on an OTP `:peer` beside the pinned one
  (`hosting/FR-002`, D4 of `keep-the-gateway-and-product-compatible`). The refs
  are the rows of `ops/baselines/gateway_wire.tsv`.
  """

  @root Path.expand("../../../..", __DIR__)
  @repo "https://github.com/FoundryStack/ex_sandbox.git"

  @doc "The refs the baseline table names."
  def refs do
    @root
    |> Path.join("ops/baselines/gateway_wire.tsv")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Enum.map(&(&1 |> String.split("\t") |> hd()))
  end

  @doc "A peer running `ref`'s ex_sandbox, its applications started."
  def start(ref) do
    paths = [Path.dirname(:code.which(Kernel)), Path.dirname(:code.which(Logger)) | build(ref)]
    args = Enum.flat_map(paths, &[~c"-pa", String.to_charlist(&1)])

    peer =
      case :peer.start_link(%{connection: :standard_io, args: args}) do
        {:ok, peer} -> peer
        {:ok, peer, _node} -> peer
      end

    {:ok, _} = :peer.call(peer, :application, :ensure_all_started, [:telemetry])
    {:ok, _} = :peer.call(peer, :application, :ensure_all_started, [:logger])
    {module, binary, file} = :code.get_object_code(Lagrange.Hosting.GatewayWireRecorder)
    {:module, _} = :peer.call(peer, :code, :load_binary, [module, file, binary])
    peer
  end

  @doc "Starts `spec` under the peer's `kernel_safe_sup`, so it outlives the call."
  def start_child(peer, spec) do
    {:ok, pid} = :peer.call(peer, :supervisor, :start_child, [:kernel_safe_sup, spec])
    pid
  end

  defp build(ref) do
    dir = Path.join([@root, "_build/gateway_wire", ref])
    src = Path.join(dir, "src")

    unless File.exists?(Path.join(dir, "built")) do
      File.rm_rf!(dir)
      File.mkdir_p!(src)
      run!(src, "git", ["init", "-b", "main", "-q"])
      run!(src, "git", ["fetch", "-q", "--depth", "1", @repo, ref])
      run!(src, "git", ["checkout", "-q", "FETCH_HEAD"])
      run!(src, "mix", ["deps.get", "--only", "prod"])
      run!(src, "mix", ["compile"])
      File.write!(Path.join(dir, "built"), ref <> "\n")
    end

    Path.wildcard(Path.join(src, "_build/prod/lib/*/ebin"))
  end

  defp run!(cd, command, args) do
    env =
      [{"MIX_ENV", "prod"}] ++
        Enum.map(~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS), &{&1, nil})

    case System.cmd(command, args, cd: cd, env: env, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {out, status} ->
        raise "ex_sandbox #{Path.basename(Path.dirname(cd))}: #{command} #{Enum.join(args, " ")} exited #{status}\n#{out}"
    end
  end
end
