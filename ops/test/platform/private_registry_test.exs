defmodule Axonn.Platform.PrivateRegistryTest do
  @moduledoc "`platform/FR-066`: products build from versions in the platform's signed registry."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir
  @moduletag timeout: 180_000
  @moduletag slow: "builds, serves and fetches packages through mix in a shell"

  @root Path.expand("../../..", __DIR__)
  @repo "axonn_private"

  @tag scenario: "platform/FR-066/S1"
  test "a product names two packages by version and compiles from the registry", %{tmp_dir: tmp} do
    registry = release_fixtures!(tmp)
    url = serve!(registry)
    product = product!(tmp, "product", url, registry)

    assert {_, 0} = mix(product, ["deps.get"])
    assert {output, 0} = mix(product, ["run", "-e", "IO.inspect(Product.hello())"])
    assert output =~ "{:b, :a}"

    lock = File.read!(Path.join(product, "mix.lock"))
    assert lock =~ ~s({:hex, :pkg_a, "0.1.0")
    assert lock =~ ~s({:hex, :pkg_b, "0.2.0")
    assert length(Regex.scan(~r/"#{@repo}", "[0-9a-f]{64}"/, lock)) == 2
  end

  @tag scenario: "platform/FR-066/S2"
  test "an index altered without the signing key fails the fetch and installs nothing",
       %{tmp_dir: tmp} do
    registry = release_fixtures!(tmp)
    tamper!(Path.join([registry, "packages", "pkg_a"]))
    url = serve!(registry)
    product = product!(tmp, "product", url, registry)

    assert {output, status} = mix(product, ["deps.get"])
    assert status != 0
    assert output =~ "signature verification failed"
    refute File.exists?(Path.join([product, "deps", "pkg_a"]))
  end

  @tag scenario: "platform/FR-066/S3"
  test "a release naming a version already in the registry stops before writing",
       %{tmp_dir: tmp} do
    registry = release_fixtures!(tmp)
    before = snapshot(registry)
    bump!(Path.join(tmp, "pkg_b"), "0.3.0")

    error =
      assert_raise Mix.Error, fn ->
        Ops.PrivateRegistry.release!(
          [Path.join(tmp, "pkg_a"), Path.join(tmp, "pkg_b")],
          registry,
          name: @repo,
          private_key: Path.join(tmp, "key.pem")
        )
      end

    assert error.message == "already in the registry, never replaced: pkg_a-0.1.0"
    assert snapshot(registry) == before
  end

  @tag :integration_docker
  @tag shares: [:docker_host]
  test "the registry role's route refuses an unkeyed request and serves a keyed one",
       %{tmp_dir: tmp} do
    registry = release_fixtures!(tmp)
    etc = Path.join(tmp, "caddy")
    File.mkdir_p!(etc)

    File.write!(Path.join(etc, "Caddyfile"), """
    {
    \tadmin off
    }
    :8080 {
    \timport /etc/caddy/registry*.caddy
    \thandle {
    \t\trespond 404
    \t}
    }
    """)

    snippet =
      Path.join(@root, "ops/ansible/roles/registry/templates/registry.caddy.j2")
      |> File.read!()
      |> String.replace("{{ axonn_registry_read_key }}", "read-key")
      |> String.replace("{{ axonn_registry_root }}", "/srv/registry")

    File.write!(Path.join(etc, "registry.caddy"), snippet)

    {id, 0} =
      System.cmd("docker", [
        "run",
        "-d",
        "-p",
        "127.0.0.1::8080",
        "-v",
        "#{etc}:/etc/caddy:ro",
        "-v",
        "#{registry}:/srv/registry:ro",
        "caddy:2.11.7-alpine@sha256:eb4d35b7452d1ab6171fbdbe8d9275b2301dad6dad92115d91e19fb9b24d510f"
      ])

    id = String.trim(id)
    on_exit(fn -> System.cmd("docker", ["rm", "-f", id], stderr_to_stdout: true) end)
    {address, 0} = System.cmd("docker", ["port", id, "8080"])
    url = "http://" <> (address |> String.split("\n") |> hd()) <> "/hex/names"
    get = &Req.get!(url, headers: &1, retry: :transient, max_retries: 20, retry_delay: 250)

    assert get.([]).status == 401
    assert get.([{"authorization", "wrong"}]).status == 401
    keyed = get.([{"authorization", "read-key"}])
    assert keyed.status == 200
    assert keyed.body == File.read!(Path.join(registry, "names"))
  end

  defp release_fixtures!(tmp) do
    key = :public_key.generate_key({:rsa, 2048, 65_537})
    pem = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPrivateKey, key)])
    File.write!(Path.join(tmp, "key.pem"), pem)

    package!(Path.join(tmp, "pkg_a"), :pkg_a, "0.1.0", [], "def hello, do: :a")

    package!(
      Path.join(tmp, "pkg_b"),
      :pkg_b,
      "0.2.0",
      [{:pkg_a, "~> 0.1.0", repo: @repo}],
      "def hello, do: {:b, PkgA.hello()}"
    )

    registry = Path.join(tmp, "registry")

    Ops.PrivateRegistry.release!([Path.join(tmp, "pkg_a"), Path.join(tmp, "pkg_b")], registry,
      name: @repo,
      private_key: Path.join(tmp, "key.pem")
    )

    registry
  end

  defp package!(dir, app, version, deps, body) do
    module = app |> Atom.to_string() |> Macro.camelize()
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{module}.MixProject do
      use Mix.Project

      def project do
        [
          app: #{inspect(app)},
          version: #{inspect(version)},
          elixir: "~> 1.18",
          deps: #{inspect(deps)},
          description: "#{app}",
          package: [licenses: ["Apache-2.0"], links: %{}]
        ]
      end
    end
    """)

    File.write!(Path.join([dir, "lib", "#{app}.ex"]), "defmodule #{module} do\n  #{body}\nend\n")
  end

  defp bump!(dir, version) do
    path = Path.join(dir, "mix.exs")

    File.write!(
      path,
      String.replace(File.read!(path), ~r/version: "[^"]+"/, ~s(version: "#{version}"))
    )
  end

  defp product!(tmp, name, url, registry) do
    dir = Path.join(tmp, name)
    File.mkdir_p!(Path.join(dir, "lib"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Product.MixProject do
      use Mix.Project

      def project do
        [
          app: :product,
          version: "0.1.0",
          elixir: "~> 1.18",
          deps: [{:pkg_a, "0.1.0", repo: "#{@repo}"}, {:pkg_b, "0.2.0", repo: "#{@repo}"}]
        ]
      end
    end
    """)

    File.write!(Path.join([dir, "lib", "product.ex"]), """
    defmodule Product do
      def hello, do: PkgB.hello()
    end
    """)

    assert {_, 0} =
             mix(dir, [
               "hex.repo",
               "add",
               @repo,
               url,
               "--public-key",
               Path.join(registry, "public_key"),
               "--auth-key",
               "read-key"
             ])

    dir
  end

  defp mix(dir, args) do
    System.cmd("mix", args,
      cd: dir,
      stderr_to_stdout: true,
      env: [{"MIX_ENV", "dev"}, {"HEX_HOME", Path.join(dir, ".hex")}]
    )
  end

  defp serve!(dir) do
    {:ok, _} = Application.ensure_all_started(:inets)

    {:ok, pid} =
      :inets.start(:httpd,
        port: 0,
        server_name: ~c"registry",
        server_root: ~c"#{dir}",
        document_root: ~c"#{dir}",
        bind_address: {127, 0, 0, 1}
      )

    on_exit(fn -> :inets.stop(:httpd, pid) end)
    "http://127.0.0.1:#{:httpd.info(pid)[:port]}"
  end

  defp tamper!(path) do
    <<head::binary-size(16), byte, rest::binary>> = :zlib.gunzip(File.read!(path))
    File.write!(path, :zlib.gzip(<<head::binary, Bitwise.bxor(byte, 1), rest::binary>>))
  end

  defp snapshot(dir) do
    Path.wildcard(Path.join(dir, "**"), match_dot: true)
    |> Enum.reject(&File.dir?/1)
    |> Map.new(&{Path.relative_to(&1, dir), File.read!(&1)})
  end
end
