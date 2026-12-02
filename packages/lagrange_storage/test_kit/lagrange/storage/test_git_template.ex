if Mix.env() == :test do
  defmodule Lagrange.Storage.TestGitTemplate do
    use Boundary,
      top_level?: true,
      deps: [Lagrange.Storage.Filesystem, Lagrange.Storage.Workspace.Session]

    @moduledoc """
    A workspace as `Lagrange.Storage.Workspace.Session.ensure/1` leaves an empty
    directory, built once per test module and copied into each test
    (`testing/FR-052`): `setup_all {Lagrange.Storage.TestGitTemplate, :ensured}`,
    `setup {Lagrange.Storage.TestGitTemplate, :install}`, then `copy!/1`. The tag
    `template_files` (path => contents) seeds the baseline commit.
    """
    @moduledoc tier: :internal

    @doc false
    def ensured(%{module: module} = context) do
      root =
        Path.join([
          Lagrange.Storage.Filesystem.root(),
          "git-template",
          "#{inspect(module)}-#{System.unique_integer([:positive])}"
        ])

      for {path, contents} <- Map.get(context, :template_files, %{}) do
        File.mkdir_p!(Path.dirname(Path.join(root, path)))
        File.write!(Path.join(root, path), contents)
      end

      File.mkdir_p!(root)
      ExUnit.Callbacks.on_exit(fn -> File.rm_rf(root) end)
      {:ok, ^root} = Lagrange.Storage.Workspace.Session.ensure(root)
      %{template: root}
    end

    @doc false
    def install(%{template: template}) do
      Process.put(__MODULE__, template)
      :ok
    end

    @doc false
    @spec workspace!(String.t()) :: Path.t()
    def workspace!(group) do
      root =
        Path.join([
          Lagrange.Storage.Filesystem.root(),
          group,
          "w-#{System.unique_integer([:positive])}"
        ])

      ExUnit.Callbacks.on_exit(fn -> File.rm_rf!(root) end)
      copy!(Process.get(__MODULE__), root)
    end

    @doc false
    @spec copy!(Path.t()) :: Path.t()
    def copy!(dest), do: copy!(Process.get(__MODULE__), dest)

    @doc false
    @spec copy!(Path.t(), Path.t()) :: Path.t()
    def copy!(template, dest) do
      File.mkdir_p!(dest)
      source = Path.join(template, ".")

      case System.cmd("cp", cp_args(source, dest), stderr_to_stdout: true) do
        {_, 0} -> dest
        _ -> File.cp_r!(source, dest) && dest
      end
    end

    defp cp_args(template, dest) do
      case :os.type() do
        {:unix, :darwin} -> ["-Rc", template, dest]
        _ -> ["-Rf", "--reflink=auto", template, dest]
      end
    end
  end
end
