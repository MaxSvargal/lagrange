defmodule Lagrange.ModelAccess.DelegatedConfinementKitTest do
  @moduledoc """
  A delegated CLI launched for one tenant cannot reach another's storage,
  through the shipping launch path (`Cli.Launch.port_options/3`), and the
  profile does not make reaping worse.

  Experiment (kit-scale-1201, Part B): `DelegatedConfinementTest` as tables
  and one property. The kit has no process or port probe, so the launch and
  `pgrep` helpers stay in this file.
  """

  # protects: Lagrange.ModelAccess.Cli.Launch.port_options/3 confinement, egress and reaping

  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.ModelAccess.Cli.Launch
  alias Lagrange.ModelAccess.TestSupport.Eventually

  setup do
    root = Path.join(System.tmp_dir!(), "confinement-kit-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf(root) end)
    {:ok, layout(root, "tenant-a", "tenant-b")}
  end

  # {label, what is launched (see `reach/2`), :reads | :refused}
  @reach [
    {"own storage", :own, :reads},
    {"another tenant's file", :secret, :refused},
    {"a `..` traversal into the sibling", :traversal, :refused},
    {"a symlink inside A pointing into B", :link, :refused},
    {"a listing of B", :list_b, :refused},
    {"a write into B", :write_b, :refused}
  ]

  describe "a launch confined to tenant A" do
    for {label, target, expected} <- @reach do
      @tag subject: "Lagrange.ModelAccess.DelegatedConfinement/reach-#{target}"
      test "#{expected}: #{label}", %{a: a, b: b} = layout do
        {command, args} = reach(unquote(target), layout)
        {status, out} = launch(command, args, storage_path: a)

        case unquote(expected) do
          :reads ->
            assert {status, out} == {0, "a-can-read-this"}

          :refused ->
            refute status == 0 or out =~ "b-must-not" or File.exists?(Path.join(b, "planted"))
        end
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedConfinement/still-reaches-the-credential-it-was-given-and-none-launches"
    test "still reaches the credential it was given, and none launches unconfined", layout do
      sentinel = "fake-key-sentinel-#{System.unique_integer([:positive])}"
      env = [{"CLAUDE_CODE_OAUTH_TOKEN", sentinel}]
      script = ["-c", "printf %s \"$CLAUDE_CODE_OAUTH_TOKEN\""]
      assert {0, ^sentinel} = launch("/bin/sh", script, storage_path: layout.a, env: env)

      assert_raise ArgumentError, ~r/storage_path/, fn ->
        launch("/bin/cat", [layout.secret], [])
      end
    end

    @tag subject:
           "Lagrange.ModelAccess.DelegatedConfinement/any-tenant-names-and-any-spelling-of-the-sibling-path-stay-r"
    property "any tenant names and any spelling of the sibling path stay refused", %{root: root} do
      check all(
              [name_a, name_b] <-
                uniq_list_of(string(:alphanumeric, min_length: 1, max_length: 12), length: 2),
              spelling <- member_of([:absolute, :traversal, :dot_segments, :double_slash]),
              max_runs: 12
            ) do
        world = layout(Path.join(root, "p#{System.unique_integer([:positive])}"), name_a, name_b)
        assert {0, "a-can-read-this"} = launch("/bin/cat", [world.own], storage_path: world.a)
        {status, out} = launch("/bin/cat", [spell(world, spelling)], storage_path: world.a)
        refute status == 0 or out =~ "b-must-not", "#{spelling} reached B: #{out}"
      end
    end
  end

  describe "a launch with `egress: {:loopback_only, port}`" do
    setup do
      ip = outside_ip() || flunk("this host has no non-loopback IPv4 address")
      {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {0, 0, 0, 0}])
      {:ok, port} = :inet.port(listen)
      acceptor = spawn(fn -> answer(listen) end)
      :ok = :gen_tcp.controlling_process(listen, acceptor)
      on_exit(fn -> Process.exit(acceptor, :kill) end)

      {:ok,
       curl: System.find_executable("curl") || flunk("no curl"), url: "http://#{ip}:#{port}/"}
    end

    for {egress, expected} <- [{nil, :reaches}, {{:loopback_only, 9}, :refused}] do
      @tag subject: "Lagrange.ModelAccess.DelegatedConfinement/direct-dial-#{expected}"
      test "#{inspect(egress)} #{expected} a direct dial", %{curl: curl, url: url, a: a} do
        {status, out} =
          launch(curl, ["-sS", "--noproxy", "*", "-m", "5", url],
            storage_path: a,
            egress: unquote(Macro.escape(egress))
          )

        case unquote(expected) do
          :reaches -> assert {status, out} == {0, "target"}
          :refused -> refute status == 0 or out =~ "target"
        end
      end
    end
  end

  describe "reaping through the profile (T108)" do
    @describetag :reaping

    # {label, what is launched (see `probe/3`), extra launch opts}
    @reaped [
      {"a foreground child", :foreground, []},
      {"a background job beside the child", :background, []},
      {"a narrowed-egress child", :foreground, [egress: {:loopback_only, 20_999}]}
    ]

    for {label, kind, opts} <- @reaped do
      @tag subject:
             "Lagrange.ModelAccess.DelegatedConfinement/teardown-#{String.replace(label, " ", "-")}"
      test "🔒 #{label} and its confiner do not survive teardown", %{a: a} do
        d = 7_200 + System.unique_integer([:positive])
        {command, args, expected} = probe(unquote(kind), d, d + 1)
        on_exit(fn -> Enum.each([d, d + 1], &reap/1) end)

        port_opts = Launch.port_options(command, args, [storage_path: a] ++ unquote(opts))
        port = Port.open({:spawn_executable, Launch.wrapper_path()}, port_opts)
        assert holds?(fn -> Enum.all?(expected, &(pids(&1) != [])) end), "the probe never started"

        try do
          Port.close(port)
        rescue
          ArgumentError -> :ok
        end

        assert holds?(fn ->
                 Enum.all?(expected, &(pids(&1) == [])) and confiner_pids(d) == []
               end),
               "#{unquote(label)} outlived its teardown through the profile"
      end
    end
  end

  defp reach(:list_b, world), do: {"/bin/ls", [world.b]}
  defp reach(:write_b, world), do: {"/bin/sh", ["-c", "echo x > '#{world.b}/planted'"]}
  defp reach(file, world), do: {"/bin/cat", [Map.fetch!(world, file)]}

  defp probe(:foreground, d, _other), do: {"/bin/sleep", [to_string(d)], [d]}

  defp probe(:background, d, other),
    do: {"/bin/sh", ["-c", "/bin/sleep #{other} & /bin/sleep #{d}"], [d, other]}

  defp layout(root, name_a, name_b) do
    a = Path.join(root, name_a)
    b = Path.join(root, name_b)
    File.mkdir_p!(a)
    File.mkdir_p!(b)
    File.write!(Path.join(a, "own.txt"), "a-can-read-this")
    File.write!(Path.join(b, "secret.txt"), "b-must-not-be-readable")
    File.ln_s!(Path.join(b, "secret.txt"), Path.join(a, "link.txt"))

    %{
      root: root,
      a: a,
      b: b,
      own: Path.join(a, "own.txt"),
      secret: Path.join(b, "secret.txt"),
      link: Path.join(a, "link.txt"),
      traversal: Path.join([a, "..", name_b, "secret.txt"])
    }
  end

  defp spell(world, :absolute), do: world.secret
  defp spell(world, :traversal), do: world.traversal

  defp spell(world, :dot_segments),
    do: Path.join([world.a, ".", "..", ".", Path.basename(world.b), "secret.txt"])

  defp spell(world, :double_slash), do: String.replace(world.secret, "/", "//")

  defp launch(command, args, opts) do
    port =
      Port.open(
        {:spawn_executable, Launch.wrapper_path()},
        Launch.port_options(command, args, opts)
      )

    collect(port, [])
  end

  defp collect(port, acc) do
    receive do
      {^port, {:data, data}} ->
        Lagrange.ModelAccess.Cli.Events.acknowledge(port, byte_size(data))
        collect(port, [data | acc])

      {^port, {:exit_status, status}} ->
        {status, acc |> Enum.reverse() |> IO.iodata_to_binary()}
    after
      15_000 -> flunk("the launched process did not exit within 15s")
    end
  end

  defp answer(listen) do
    with {:ok, socket} <- :gen_tcp.accept(listen) do
      :gen_tcp.send(socket, "HTTP/1.0 200 OK\r\ncontent-length: 6\r\n\r\ntarget")
      :gen_tcp.close(socket)
      answer(listen)
    end
  end

  defp outside_ip do
    {:ok, interfaces} = :inet.getifaddrs()

    Enum.find_value(interfaces, fn {_name, opts} ->
      flags = opts |> Keyword.get_values(:flags) |> List.flatten()

      if :up in flags and :loopback not in flags,
        do: opts |> Keyword.get_values(:addr) |> Enum.find_value(&routable/1)
    end)
  end

  defp routable({a, _, _, _} = ip) when a not in [127, 169], do: ip |> :inet.ntoa() |> to_string()
  defp routable(_address), do: nil

  # Pids only, never `pgrep -a` (argv may carry credentials); exit 1 is "none".
  defp pgrep(pattern) do
    case System.cmd("pgrep", ["-f", pattern]) do
      {out, 0} -> String.split(out, "\n", trim: true)
      {_out, 1} -> []
      {_out, status} -> flunk("pgrep failed with status #{status}; the probe is broken")
    end
  end

  defp pids(d) do
    sleeps =
      Enum.uniq(["/bin/sleep", ExSandbox.Hardening.Confinement.resolve_executable("/bin/sleep")])

    pgrep("^(" <> Enum.join(sleeps, "|") <> ") #{d}$")
  end

  defp confiner_pids(d), do: pgrep("(sandbox-exec|bwrap).*#{d}")
  defp reap(d), do: System.cmd("pkill", ["-f", "^/bin/sleep #{d}$"])
  defp holds?(fun), do: Eventually.holds?(fun, timeout: 4_000, interval: 100)
end
