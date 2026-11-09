defmodule LagrangeHost.ProxyTest do
  @moduledoc "`host.converge` through a SOCKS5 proxy, its credential only in the environment."
  use ExUnit.Case, async: true

  alias LagrangeHost.Proxy

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @url "socks5://us%40er:p%2Fw@proxy.test:1080"

  test "no proxy named leaves the run as it was" do
    assert Proxy.env(%{}) == []
    assert Proxy.env(%{"LAGRANGE_HOST_PROXY" => ""}) == []
    assert Proxy.target(%{}) == nil
  end

  test "the URL stays in the environment and the arguments name none of it" do
    env = Map.new(Proxy.env(%{"LAGRANGE_HOST_PROXY" => @url}))

    assert env["LAGRANGE_HOST_PROXY"] == @url
    assert env["ANSIBLE_SSH_COMMON_ARGS"] =~ "ProxyCommand="
    assert env["ANSIBLE_SSH_COMMON_ARGS"] =~ "socks5-connect.py' %h %p"
    refute env["ANSIBLE_SSH_COMMON_ARGS"] =~ "p%2Fw"
    refute env["ANSIBLE_SSH_CONTROL_PATH_DIR"] =~ "p%2Fw"
  end

  test "the proxy gets a control path directory, and another proxy another one" do
    dir = fn url ->
      Map.new(Proxy.env(%{"LAGRANGE_HOST_PROXY" => url}))["ANSIBLE_SSH_CONTROL_PATH_DIR"]
    end

    assert Path.type(dir.(@url)) == :absolute
    assert dir.(@url) != dir.("socks5://other.test:1080")
  end

  test "an operator's own ssh arguments are kept" do
    env = %{"LAGRANGE_HOST_PROXY" => @url, "ANSIBLE_SSH_COMMON_ARGS" => "-o Foo=bar"}

    assert Map.new(Proxy.env(env))["ANSIBLE_SSH_COMMON_ARGS"] =~ ~r/\A-o Foo=bar -o ProxyCommand=/
  end

  test "the URL can come from a file", %{tmp_dir: dir} do
    file = Path.join(dir, "proxy.url")
    File.write!(file, @url <> "\n")
    vars = %{"LAGRANGE_HOST_PROXY_FILE" => file}

    assert {"LAGRANGE_HOST_PROXY", @url} in Proxy.env(vars)
    assert Proxy.target(vars) == "proxy.test:1080"
  end

  test "a bad URL is refused without printing it" do
    error =
      assert_raise ArgumentError, fn ->
        Proxy.env(%{"LAGRANGE_HOST_PROXY" => "http://user:secret@proxy.test:1080"})
      end

    refute error.message =~ "secret"
  end

  test "the connector authenticates, asks for the target and joins the streams" do
    {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
    {:ok, port} = :inet.port(listener)
    test = self()

    Task.start_link(fn ->
      {:ok, sock} = :gen_tcp.accept(listener)
      {:ok, <<5, 1, 2>>} = :gen_tcp.recv(sock, 3)
      :ok = :gen_tcp.send(sock, <<5, 2>>)
      {:ok, <<1, 5, "us@er", 3, "p/w">>} = :gen_tcp.recv(sock, 11)
      :ok = :gen_tcp.send(sock, <<1, 0>>)
      {:ok, <<5, 1, 0, 3, 9, "host.test", 22::16>>} = :gen_tcp.recv(sock, 16)
      :ok = :gen_tcp.send(sock, <<5, 0, 0, 1, 0, 0, 0, 0, 0, 0>>)
      :ok = :gen_tcp.send(sock, "SSH-2.0-fake\n")
      {:ok, "ping"} = :gen_tcp.recv(sock, 4)
      send(test, :target_heard_stdin)
      :gen_tcp.close(sock)
    end)

    {env, connect} = connector("socks5://us%40er:p%2Fw@127.0.0.1:#{port}")

    {out, status} =
      System.cmd("sh", ["-c", ~s(printf ping | exec "$0" "$@"), connect, "host.test", "22"],
        env: env
      )

    assert status == 0
    assert out == "SSH-2.0-fake\n"
    assert_receive :target_heard_stdin
  end

  defp connector(url) do
    {[{"LAGRANGE_HOST_PROXY", url}], Path.join(LagrangeHost.priv(), "bin/socks5-connect.py")}
  end
end
