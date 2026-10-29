defmodule LagrangeHost.Tools do
  @moduledoc """
  Installs the collections the product's playbook needs, once per `requirements.yml`
  (`deployment/FR-079`). A stamp in the collections directory holds the file's hash, and a
  matching stamp skips the install.
  """

  @stamp ".requirements.sha256"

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

    args = [
      "--from",
      "ansible-core==" <> LagrangeHost.ansible_core(config, root),
      "ansible-galaxy",
      "collection",
      "install",
      "-r",
      requirements,
      "-p",
      Path.join(dir, ".collections"),
      "--force"
    ]

    case install.(args) do
      0 ->
        File.mkdir_p!(Path.dirname(stamp))
        File.write!(stamp, hash)
        :installed

      status ->
        raise "ansible-galaxy exited #{status} installing #{requirements}"
    end
  end

  defp galaxy(args, dir) do
    {_, status} = System.cmd("uvx", args, cd: dir, into: IO.stream(), stderr_to_stdout: true)
    status
  end
end
