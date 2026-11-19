defmodule LagrangeHost.ServicesOutdated do
  @moduledoc """
  Compares the `LAGRANGE_*` pins of `services.env` (`deployment/FR-053`) with what
  upstream offers: the newest patch of each pin's series, and the replacement lines
  for the ones behind. A pin the file does not name is not compared.

  `check/2` is pure over a source: `apt` maps a package to its versions,
  `garage` lists Garage's tags, `tags` lists an image repository's tags containing a series hint,
  `digest` resolves `repo:tag` to its index digest and `sha256` resolves a
  Garage version and architecture (`x86_64`, `aarch64`) to its binary's checksum.
  """
  @moduledoc tier: :internal

  @type finding :: %{pin: String.t(), current: String.t(), newer: String.t(), lines: [String.t()]}

  @apt [
    {"LAGRANGE_POSTGRES_APT", "LAGRANGE_POSTGRES_VERSION", :postgres},
    {"LAGRANGE_PGVECTOR_APT", "LAGRANGE_PGVECTOR_VERSION", :pgvector},
    {"LAGRANGE_PGBOUNCER_APT", "LAGRANGE_PGBOUNCER_VERSION", "pgbouncer"},
    {"LAGRANGE_CADDY_APT", "LAGRANGE_CADDY_VERSION", "caddy"},
    {"LAGRANGE_MISE_APT", "LAGRANGE_MISE_VERSION", "mise"}
  ]

  @doc "The `LAGRANGE_*` pins of a `services.env` text, by `LagrangeHost.Playbook.pin_line/0`."
  @spec parse(String.t()) :: %{String.t() => String.t()}
  def parse(text) do
    for [_line, "LAGRANGE_" <> _ = key, value] <-
          Regex.scan(Regex.compile!(LagrangeHost.Playbook.pin_line(), "m"), text),
        into: %{},
        do: {key, value}
  end

  @doc """
  The pins the host at `root` runs, as the generated `lagrange_pin` reads them: the framework's
  file, `LAGRANGE_SERVICES_FILE` or `deps/lagrange/services.env`, with the product's merged over it.
  `:vars` is the environment read, the system's by default.
  """
  @spec read(Path.t(), keyword()) :: %{String.t() => String.t()}
  def read(root, opts \\ []) do
    framework =
      case Map.get(Keyword.get(opts, :vars, System.get_env()), "LAGRANGE_SERVICES_FILE") do
        value when value in [nil, ""] -> Path.join(root, "deps/lagrange/services.env")
        path -> path
      end

    [framework, Path.join(root, "services.env")]
    |> Enum.filter(&File.regular?/1)
    |> Enum.reduce(%{}, &Map.merge(&2, read_pins(&1)))
  end

  defp read_pins(path) do
    text = File.read!(path)

    if Regex.match?(~r/^AXONN_\w+=/m, text) do
      IO.puts(:stderr, "#{path}: AXONN_* pins are not read; rename them to LAGRANGE_*")
    end

    parse(text)
  end

  @doc "The findings, empty when every pin is on the newest patch of its series."
  @spec check(%{String.t() => String.t()}, map()) :: [finding()]
  def check(pin, source) do
    Enum.flat_map(@apt, &apt_finding(&1, pin, source)) ++
      garage_finding(pin, source) ++
      Enum.flat_map(images(pin), &image_finding(&1, source))
  end

  @doc "The package versions of a Debian `Packages` index, by package name."
  @spec parse_packages(String.t()) :: %{String.t() => [String.t()]}
  def parse_packages(text) do
    for stanza <- String.split(text, ~r/\n\s*\n/, trim: true),
        [_, name] <- [Regex.run(~r/^Package:\s*(\S+)/m, stanza)],
        [_, version] <- [Regex.run(~r/^Version:\s*(\S+)/m, stanza)],
        reduce: %{} do
      acc -> Map.update(acc, name, [version], &[version | &1])
    end
  end

  @doc "The report: each pin behind, then the lines to paste into `services.env`."
  @spec render([finding()]) :: String.t()
  def render(findings) do
    behind = for f <- findings, do: "#{f.pin} is #{f.current}; #{f.newer} is out"
    lines = findings |> Enum.flat_map(& &1.lines) |> Enum.uniq()
    Enum.join(behind ++ ["", "Replace in services.env:" | lines], "\n")
  end

  defp apt_finding({apt_key, version_key, package}, pin, source) do
    current = pin[apt_key]
    package = package_name(package, pin)
    versions = Map.get(source.apt, package, [])

    case newest_patch(current, versions, &base/1, & &1) do
      nil ->
        []

      newer ->
        [
          %{
            pin: apt_key,
            current: current,
            newer: newer,
            lines: ["#{version_key}=#{base(newer)}", "#{apt_key}=#{newer}"]
          }
        ]
    end
  end

  defp package_name(:postgres, pin), do: "postgresql-#{major(pin)}"
  defp package_name(:pgvector, pin), do: "postgresql-#{major(pin)}-pgvector"
  defp package_name(name, _pin), do: name

  defp major(pin),
    do: pin["LAGRANGE_POSTGRES_VERSION"] |> to_string() |> String.split(".") |> hd()

  defp garage_finding(pin, source) do
    current = pin["LAGRANGE_GARAGE_VERSION"]

    case newest_patch(current, source.garage, &String.trim_leading(&1, "v"), & &1) do
      nil ->
        []

      newer ->
        [
          %{
            pin: "LAGRANGE_GARAGE_VERSION",
            current: current,
            newer: newer,
            lines: [
              "LAGRANGE_GARAGE_VERSION=#{newer}",
              "LAGRANGE_GARAGE_SHA256=#{source.sha256.(newer, "x86_64")}",
              "LAGRANGE_GARAGE_SHA256_AARCH64=#{source.sha256.(newer, "aarch64")}"
            ]
          }
        ]
    end
  end

  defp images(pin) do
    for {key, value} <- pin,
        String.ends_with?(key, "_IMAGE"),
        [_, repo, tag, digest] <- [Regex.run(~r/^([^:@]+):([^@]+)@(sha256:\w+)$/, value)],
        do: {key, repo, tag, digest}
  end

  defp image_finding({key, repo, tag, digest}, source) do
    case split_tag(tag) do
      {prefix, parts, suffix} when length(parts) >= 3 ->
        candidates =
          for t <- source.tags.(repo, hint(prefix, parts)),
              tag_parts(t, prefix, suffix, parts),
              do: t

        newer = newest_patch(tag, candidates, &tag_version/1, &tag_version/1)
        (newer && [image_behind(key, repo, tag, newer, source)]) || []

      _rolling ->
        fresh = source.digest.("#{repo}:#{tag}")
        if fresh == digest, do: [], else: [image_behind(key, repo, tag, tag, source)]
    end
  end

  defp hint(prefix, parts),
    do: prefix <> (parts |> Enum.drop(-1) |> Enum.join(".")) <> "."

  defp image_behind(key, repo, tag, newer, source) do
    reference = "#{repo}:#{newer}@#{source.digest.("#{repo}:#{newer}")}"
    %{pin: key, current: tag, newer: newer, lines: ["#{key}=#{reference}"]}
  end

  defp split_tag(tag) do
    with [_, prefix, version, suffix] <- Regex.run(~r/^(v?)(\d+(?:\.\d+)*)(.*)$/, tag) do
      {prefix, Enum.map(String.split(version, "."), &String.to_integer/1), suffix}
    end
  end

  defp tag_version(tag), do: tag |> then(&Regex.run(~r/\d+(?:\.\d+)*/, &1)) |> hd()

  defp tag_parts(tag, prefix, suffix, parts) do
    with true <- String.starts_with?(tag, prefix) and String.ends_with?(tag, suffix),
         [_, version] <- Regex.run(~r/^#{prefix}(\d+(?:\.\d+)*)#{Regex.escape(suffix)}$/, tag) do
      numbers = Enum.map(String.split(version, "."), &String.to_integer/1)
      length(numbers) == length(parts) and series(numbers) == series(parts)
    else
      _ -> false
    end
  end

  defp newest_patch(nil, _versions, _to_base, _order), do: nil

  defp newest_patch(current, versions, to_base, order) do
    mine = numbers(to_base.(current))

    versions
    |> Enum.filter(fn v ->
      theirs = numbers(to_base.(v))
      length(theirs) == length(mine) and series(theirs) == series(mine)
    end)
    |> Enum.filter(&(numbers(order.(&1)) > numbers(order.(current))))
    |> Enum.max_by(&numbers(order.(&1)), fn -> nil end)
  end

  defp base(version), do: version |> String.split("-") |> hd()

  defp numbers(version),
    do: ~r/\d+/ |> Regex.scan(version) |> Enum.map(&(&1 |> hd() |> String.to_integer()))

  defp series(numbers) when length(numbers) >= 3, do: Enum.drop(numbers, -1)
  defp series(numbers), do: Enum.take(numbers, 1)
end
