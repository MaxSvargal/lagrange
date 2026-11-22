defmodule LagrangeHost.Tools do
  @moduledoc """
  Installs the collections the product's playbook needs, once per `requirements.yml`
  (`deployment/FR-079`). A stamp in the collections directory holds the file's hash, and a
  matching stamp skips the install. A failed install is tried three times, since a
  download Galaxy resets fails it. Each install goes to its own directory and is renamed
  into place, so concurrent runs never write into one tree.
  """

  @stamp ".requirements.sha256"
  @attempts 3

  @doc """
  Installs `requirements.yml` beside the playbook into its `.collections` unless the
  stamp matches. `install` runs `ansible-galaxy` with the given args and returns its status;
  it defaults to the pinned `uvx` runner.
  """
  @spec ensure(LagrangeHost.config(), Path.t(), keyword()) :: :installed | :current | :none
  def ensure(config, root, opts \\ []),
    do: ensure_dir(config, root, config.playbook |> Path.expand(root) |> Path.dirname(), opts)

  @doc false
  @spec ensure_dir(LagrangeHost.config(), Path.t(), Path.t(), keyword()) ::
          :installed | :current | :none
  def ensure_dir(config, root, dir, opts \\ []) do
    requirements = Path.join(dir, "requirements.yml")
    stamp = Path.join([dir, ".collections", @stamp])

    if File.regular?(requirements) do
      hash = :crypto.hash(:sha256, File.read!(requirements)) |> Base.encode16(case: :lower)

      if File.read(stamp) == {:ok, hash},
        do: :current,
        else: install(config, root, dir, requirements, stamp, hash, opts)
    else
      :none
    end
  end

  defp install(config, root, dir, requirements, stamp, hash, opts) do
    install = Keyword.get(opts, :install, &galaxy(&1, dir))
    target = Path.dirname(stamp)
    fresh = "#{target}.#{System.pid()}-#{System.unique_integer([:positive])}"

    args = [
      "--from",
      "ansible-core==" <> LagrangeHost.ansible_core(config, root),
      "ansible-galaxy",
      "collection",
      "install",
      "-r",
      requirements,
      "-p",
      fresh,
      "--force"
    ]

    try do
      case attempt(install, args, @attempts) do
        0 ->
          File.mkdir_p!(fresh)
          File.write!(Path.join(fresh, @stamp), hash)
          swap(fresh, target, stamp, hash)
          :installed

        status ->
          raise "ansible-galaxy exited #{status} installing #{requirements}"
      end
    after
      File.rm_rf!(fresh)
    end
  end

  defp attempt(install, args, tries) do
    case install.(args) do
      0 -> 0
      _ when tries > 1 -> attempt(install, args, tries - 1)
      status -> status
    end
  end

  defp swap(fresh, target, stamp, hash) do
    case File.rename(fresh, target) do
      :ok ->
        :ok

      {:error, _} ->
        if File.read(stamp) != {:ok, hash} do
          stale = "#{target}.stale.#{System.pid()}-#{System.unique_integer([:positive])}"
          File.rename(target, stale)
          File.rename(fresh, target)
          File.rm_rf!(stale)
        end
    end
  end

  defp galaxy(args, dir) do
    {_, status} = System.cmd("uvx", args, cd: dir, into: IO.stream(), stderr_to_stdout: true)
    status
  end
end
