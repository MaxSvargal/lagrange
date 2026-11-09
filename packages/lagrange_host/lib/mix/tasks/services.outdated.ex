defmodule Mix.Tasks.Services.Outdated do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Fails when a pin in services.env is behind a newer patch of its series"

  @moduledoc """
  Compares each `LAGRANGE_*` pin with PGDG's `noble-pgdg` index, Caddy's and mise's
  apt indexes, Garage's tags and each image's registry tags (`deployment/FR-053`).
  Exits 1 naming each pin behind and prints the lines that replace it, with the
  image digests from `docker buildx imagetools inspect`. It reads the framework's
  `services.env` with the product's merged over it; `--pin` reads that one file.

      mix services.outdated
      mix services.outdated --pin path/to/services.env
  """

  use Mix.Task

  @pgdg "https://apt.postgresql.org/pub/repos/apt/dists/noble-pgdg/main/binary-amd64/Packages.gz"
  @caddy "https://dl.cloudsmith.io/public/caddy/stable/deb/debian/dists/any-version/main/binary-amd64/Packages"
  @mise "https://mise.jdx.dev/deb/dists/stable/main/binary-amd64/Packages"
  @garage_tags "https://git.deuxfleurs.fr/api/v1/repos/Deuxfleurs/garage/tags?limit=50"
  @garage_binary "https://garagehq.deuxfleurs.fr/_releases/~s/~a-unknown-linux-musl/garage"

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: [pin: :string])
    Application.ensure_all_started(:req)

    pin =
      case opts[:pin] do
        nil -> LagrangeHost.ServicesOutdated.read(File.cwd!())
        path -> path |> File.read!() |> LagrangeHost.ServicesOutdated.parse()
      end

    if pin == %{}, do: Mix.raise("no LAGRANGE_* pin in #{opts[:pin] || "services.env"}")

    case LagrangeHost.ServicesOutdated.check(pin, source()) do
      [] -> Mix.shell().info("services.env is on the newest patch of every series")
      findings -> Mix.raise(LagrangeHost.ServicesOutdated.render(findings))
    end
  end

  defp source do
    %{
      apt: apt(),
      garage: for(%{"name" => name} <- get!(@garage_tags).body, do: name),
      tags: &tags/2,
      digest: &digest/1,
      sha256: &sha256/2
    }
  end

  defp apt do
    [@pgdg, @caddy, @mise]
    |> Enum.map(&packages/1)
    |> Enum.reduce(%{}, &Map.merge(&2, &1, fn _, a, b -> a ++ b end))
  end

  defp packages(url) do
    body = get!(url, decode_body: false).body
    body = if String.ends_with?(url, ".gz"), do: :zlib.gunzip(body), else: body
    LagrangeHost.ServicesOutdated.parse_packages(body)
  end

  defp tags(repo, hint) do
    repo = if String.contains?(repo, "/"), do: repo, else: "library/#{repo}"
    page("https://hub.docker.com/v2/repositories/#{repo}/tags?page_size=100&name=#{hint}", 5)
  end

  defp page(_url, 0), do: []
  defp page(nil, _left), do: []

  defp page(url, left) do
    body = get!(url).body
    for(%{"name" => name} <- body["results"], do: name) ++ page(body["next"], left - 1)
  end

  defp digest(reference) do
    args = ["buildx", "imagetools", "inspect", reference, "--format", "{{.Manifest.Digest}}"]

    case System.cmd("docker", args, stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      {out, _} -> Mix.raise("docker buildx imagetools inspect #{reference}: #{out}")
    end
  end

  defp sha256(version, arch) do
    url = @garage_binary |> String.replace("~s", version) |> String.replace("~a", arch)
    script = ~S[set -o pipefail; curl -fsSL "$1" | { sha256sum 2>/dev/null || shasum -a 256; }]

    case System.cmd("bash", ["-c", script, "bash", url], stderr_to_stdout: true) do
      {out, 0} -> out |> String.split() |> hd()
      {out, _} -> Mix.raise("checksum of #{url}: #{out}")
    end
  end

  defp get!(url, opts \\ []) do
    response = Req.get!(url, Keyword.merge([retry: :transient, receive_timeout: 60_000], opts))
    if response.status == 200, do: response, else: Mix.raise("#{url} answered #{response.status}")
  end
end
