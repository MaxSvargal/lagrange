defmodule Ops.PrivateRegistry do
  @moduledoc "Releases packages to a static, signed Hex registry directory (`platform/FR-066`)."

  @doc """
  Builds each package with `mix hex.build`, refuses a name and version
  already in `target/tarballs` before writing anything there, then copies
  the tarballs in and rebuilds the signed index with `mix hex.registry
  build`. Returns the tarball names written.
  """
  @spec release!([Path.t()], Path.t(), name: String.t(), private_key: Path.t()) :: [String.t()]
  def release!(package_dirs, target, opts) do
    name = Keyword.fetch!(opts, :name)
    private_key = Path.expand(Keyword.fetch!(opts, :private_key))
    target = Path.expand(target)
    tarballs = Path.join(target, "tarballs")
    staging = Path.join(System.tmp_dir!(), "ops-release-#{System.unique_integer([:positive])}")
    File.mkdir_p!(staging)

    try do
      built = package_dirs |> Enum.with_index() |> Enum.map(&build!(&1, staging))
      refuse_released!(built, tarballs)
      File.mkdir_p!(tarballs)
      for {file, path} <- built, do: File.cp!(path, Path.join(tarballs, file))

      mix!(
        ["hex.registry", "build", target, "--name", name, "--private-key", private_key],
        target
      )

      Enum.map(built, &elem(&1, 0))
    after
      File.rm_rf!(staging)
    end
  end

  defp build!({dir, index}, staging) do
    path = Path.join(staging, "#{index}.tar")
    mix!(["hex.build", "--output", path], Path.expand(dir))

    {:ok, [{_, metadata}]} =
      :erl_tar.extract(~c"#{path}", [:memory, files: [~c"metadata.config"]])

    config = Path.join(staging, "#{index}.config")
    File.write!(config, metadata)
    {:ok, terms} = :file.consult(~c"#{config}")
    terms = Map.new(terms)
    {"#{terms["name"]}-#{terms["version"]}.tar", path}
  end

  defp refuse_released!(built, tarballs) do
    released =
      case File.ls(tarballs) do
        {:ok, files} -> MapSet.new(files)
        {:error, :enoent} -> MapSet.new()
      end

    case Enum.filter(built, fn {file, _} -> file in released end) do
      [] ->
        :ok

      taken ->
        Mix.raise(
          "already in the registry, never replaced: " <>
            Enum.map_join(taken, ", ", fn {file, _} -> Path.rootname(file) end)
        )
    end
  end

  defp mix!(args, dir) do
    case System.cmd("mix", args, cd: dir, stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {output, status} ->
        Mix.raise("mix #{Enum.join(args, " ")} exited #{status} in #{dir}:\n#{output}")
    end
  end
end
