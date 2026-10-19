if Mix.env() == :test do
  defmodule Axonn.Platform.TestKit.GitTemplate do
    @moduledoc """
    A workspace as `Axonn.Storage.Repository.ensure/1` leaves an empty
    directory (holding `files`, when given), built once per test module and copied into each test
    (`testing/FR-052`): `ensured!/1` in `setup_all`, `copy!/2` in `setup`.
    """

    @doc false
    @spec ensured!(String.t(), %{optional(Path.t()) => iodata()}) :: Path.t()
    def ensured!(name, files \\ %{}) do
      root =
        Path.join([
          Axonn.Storage.Filesystem.root(),
          "git-template",
          "#{name}-#{System.unique_integer([:positive])}"
        ])

      File.mkdir_p!(root)

      for {path, contents} <- files do
        File.mkdir_p!(Path.dirname(Path.join(root, path)))
        File.write!(Path.join(root, path), contents)
      end

      ExUnit.Callbacks.on_exit(fn -> File.rm_rf(root) end)
      {:ok, ^root} = Axonn.Storage.Repository.ensure(root)
      root
    end

    @doc false
    @spec copy!(Path.t(), Path.t()) :: Path.t()
    def copy!(template, dest) do
      File.mkdir_p!(dest)

      case System.cmd("cp", cp_args(template, dest), stderr_to_stdout: true) do
        {_, 0} -> dest
        _ -> File.cp_r!(template, dest) && dest
      end
    end

    defp cp_args(template, dest) do
      case :os.type() do
        {:unix, :darwin} -> ["-Rc", Path.join(template, "."), dest]
        _ -> ["-R", "--reflink=auto", Path.join(template, "."), dest]
      end
    end
  end
end
