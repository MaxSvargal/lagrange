defmodule Lagrange.Storage.Repository.Availability do
  @moduledoc """
  Whether this host can keep a project's history at all: git's presence, and
  the remedy a person is shown when it is missing.

  Called through `Lagrange.Storage.Repository`, whose moduledoc states the rules
  every part keeps.
  """
  @moduledoc tier: :internal

  alias Lagrange.Storage.Repository

  # Probed as absolute paths rather than through `System.find_executable/1`:
  # see the moduledoc. Order is most-specific-first, so a Homebrew macOS host
  # is told about `brew` rather than about the Xcode command line tools.
  @package_managers [
    {["/opt/homebrew/bin/brew", "/usr/local/bin/brew"], "brew install git"},
    {["/usr/bin/apt-get", "/bin/apt-get"], "apt-get update && apt-get install -y git"},
    {["/sbin/apk", "/usr/bin/apk"], "apk add git"},
    {["/usr/bin/dnf", "/bin/dnf"], "dnf install -y git"},
    {["/usr/bin/yum", "/bin/yum"], "yum install -y git"},
    {["/usr/bin/pacman", "/bin/pacman"], "pacman -S --noconfirm git"},
    {["/usr/bin/zypper"], "zypper install -y git"}
  ]

  # ⚠️ Named so a test can assert *this host did not fall back*. Checking that
  # the remedy's first word resolves cannot: `install` resolves to
  # `/usr/bin/install` on macOS and every Linux with coreutils.
  @generic_remedy "install git from https://git-scm.com/downloads"

  @os_release_remedies %{
    "debian" => "apt-get update && apt-get install -y git",
    "ubuntu" => "apt-get update && apt-get install -y git",
    "alpine" => "apk add git",
    "fedora" => "dnf install -y git",
    "rhel" => "dnf install -y git",
    "centos" => "yum install -y git",
    "arch" => "pacman -S --noconfirm git",
    "suse" => "zypper install -y git"
  }

  @doc """
  Whether this host can run git.

  A predicate, per the project's Elixir rules. `check_available/0` is the same
  question asked by a caller that wants the refusal rather than a boolean.
  """
  @spec available?() :: boolean()
  def available? do
    case Lagrange.Env.get("PATH") do
      nil -> System.find_executable("git") != nil
      path -> :os.find_executable(~c"git", String.to_charlist(path)) != false
    end
  end

  @doc """
  `:ok` when git is runnable here, and otherwise the refusal that names what to
  install.

  The remedy is a command, not a description of git.
  """
  @spec check_available() :: :ok | {:error, Repository.unavailable()}
  def check_available do
    if available?() do
      :ok
    else
      {:error, {:git_unavailable, remedy()}}
    end
  end

  @doc """
  The command that would install git on this host.

  Never `nil`: a host this cannot identify is told to install git from
  upstream's own installer, which is still an instruction rather than a
  statement that git is missing.
  """
  @spec remedy() :: String.t()
  def remedy do
    package_manager_remedy() || os_remedy()
  end

  @doc """
  What a host nothing here can identify is told. Never a package manager, and
  never a command this host is claimed to have.
  """
  @spec generic_remedy() :: String.t()
  def generic_remedy, do: @generic_remedy

  defp package_manager_remedy do
    Enum.find_value(@package_managers, fn {paths, command} ->
      if Enum.any?(paths, &File.regular?/1), do: command
    end)
  end

  defp os_remedy do
    case :os.type() do
      {:unix, :darwin} -> "xcode-select --install"
      {:win32, _} -> "winget install --id Git.Git"
      _ -> os_release_remedy()
    end
  end

  # `/etc/os-release` is a file, so it answers on a host whose `PATH` is empty
  # and whose package manager sits somewhere `@package_managers` does not list.
  defp os_release_remedy do
    with {:ok, contents} <- File.read("/etc/os-release"),
         {:ok, command} <- match_os_release(contents) do
      command
    else
      _ -> @generic_remedy
    end
  end

  defp match_os_release(contents) do
    ids =
      ~r/^ID(?:_LIKE)?=(.*)$/m
      |> Regex.scan(contents)
      |> Enum.flat_map(fn [_, value] ->
        value |> String.trim() |> String.trim(~s(")) |> String.split(" ", trim: true)
      end)

    case Enum.find_value(ids, &Map.get(@os_release_remedies, &1)) do
      nil -> :error
      command -> {:ok, command}
    end
  end
end
