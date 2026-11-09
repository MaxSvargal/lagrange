defmodule LagrangeHost.Molecule.Image do
  @moduledoc """
  The Molecule host image (`testing/FR-1090`): `Dockerfile.molecule`'s bare
  stage, and its `pkgs` stage, which installs `packages.list`, the union of
  each role's `lagrange_<role>_packages` in `defaults/main.yml`. Each stage's
  tag carries a digest of the Dockerfile, the list and the ssh key, so a
  changed input builds a new tag once and an unchanged one builds nothing.
  """
  @moduledoc tier: :internal

  @name "lagrange-molecule-host"
  @dockerfile "Dockerfile.molecule"
  @list "packages.list"
  @header "# The packages the roles declare as lagrange_<role>_packages; written by `mix host.image_packages`.\n"

  @type stage :: :bare | :pkgs
  @type runner :: LagrangeHost.Molecule.runner()

  @doc "The package's directory holding `Dockerfile.molecule` and `packages.list`."
  @spec dir() :: Path.t()
  def dir, do: Path.join(LagrangeHost.priv(), "molecule")

  @doc "The packages the roles under `role_roots` declare, sorted, each once."
  @spec packages([Path.t()]) :: [String.t()]
  def packages(role_roots) do
    Enum.sort(
      for root <- role_roots,
          defaults <- Path.wildcard(Path.join(root, "*/defaults/main.yml")),
          package <- declared(defaults),
          uniq: true,
          do: package
    )
  end

  defp declared(defaults) do
    role = defaults |> Path.dirname() |> Path.dirname() |> Path.basename()
    key = "lagrange_#{role}_packages"

    case YamlElixir.read_from_file(defaults) do
      {:ok, %{^key => packages}} when is_list(packages) ->
        for package <- packages do
          if is_binary(package) and package =~ ~r/^[a-z0-9][a-z0-9.+-]*$/,
            do: package,
            else:
              raise(
                ArgumentError,
                "#{defaults}: #{key} holds #{inspect(package)}, not a package name"
              )
        end

      _ ->
        []
    end
  end

  @doc "The text of `packages.list` for `packages`."
  @spec text([String.t()]) :: String.t()
  def text(packages), do: @header <> Enum.map_join(Enum.sort(packages), &(&1 <> "\n"))

  @doc "Writes `packages.list` in `dir` from the roles under `role_roots`."
  @spec write([Path.t()], Path.t()) :: :ok
  def write(role_roots, dir), do: File.write!(Path.join(dir, @list), text(packages(role_roots)))

  @doc """
  `:ok` when `packages.list` in `dir` names the packages the roles under
  `role_roots` declare, else the error naming the Dockerfile and each package
  that differs.
  """
  @spec drift([Path.t()], Path.t()) :: :ok | {:error, String.t()}
  def drift(role_roots, dir) do
    declared = packages(role_roots)
    path = Path.join(dir, @list)
    listed = if File.regular?(path), do: listed(File.read!(path)), else: []

    case {declared -- listed, listed -- declared} do
      {[], []} ->
        :ok

      {missing, extra} ->
        {:error,
         "#{Path.join(dir, @dockerfile)} installs #{path}, which differs from the roles' lists:" <>
           differs("missing", missing) <> differs("not declared", extra)}
    end
  end

  defp listed(text) do
    for line <- String.split(text, "\n", trim: true),
        not String.starts_with?(line, "#"),
        do: String.trim(line)
  end

  defp differs(_what, []), do: ""
  defp differs(what, packages), do: " #{what} #{Enum.join(packages, ", ")};"

  @doc "The tag of `stage` built from `dir` with the public key `pub`."
  @spec tag(Path.t(), String.t(), stage()) :: String.t()
  def tag(dir, pub, stage) do
    inputs = [
      File.read!(Path.join(dir, @dockerfile)),
      File.read!(Path.join(dir, @list)),
      pub
    ]

    digest = :crypto.hash(:sha256, Enum.join(inputs, <<0>>)) |> Base.encode16(case: :lower)
    "#{@name}:#{stage}-#{binary_part(digest, 0, 12)}"
  end

  @doc """
  The tag of `stage`, built through `runner` when `docker image inspect`
  does not find it.
  """
  @spec ensure(runner(), Path.t(), Path.t(), stage()) ::
          {:ok, String.t()} | {:error, String.t(), String.t()}
  def ensure(runner, dir, key, stage) do
    pub = File.read!(key <> ".pub") |> String.trim()
    tag = tag(dir, pub, stage)

    case runner.("docker", ["image", "inspect", tag], stderr_to_stdout: true) do
      {_, 0} ->
        {:ok, tag}

      _ ->
        args = [
          "build",
          "-f",
          Path.join(dir, @dockerfile),
          "--target",
          Atom.to_string(stage),
          "--build-arg",
          "PUBKEY=" <> pub,
          "-t",
          tag,
          "."
        ]

        case runner.("docker", args, cd: dir, stderr_to_stdout: true) do
          {_, 0} -> {:ok, tag}
          {out, _} -> {:error, "image", out}
        end
    end
  end
end
