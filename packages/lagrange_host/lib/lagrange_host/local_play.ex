defmodule LagrangeHost.LocalPlay do
  @moduledoc """
  The one way a test runs Ansible on the machine that runs the suite.

  A role's tasks run as root on a host the operator is not at. With `-c local`
  they run as the developer, on the real machine. So the call is an opt-in and
  bounded: the working directory is scratch, never a checkout or `$HOME`;
  privilege escalation is refused (`sudo` is `false`), where a developer with
  passwordless `sudo` would otherwise get root; `LAGRANGE_LOCAL_PLAY=1` is set
  for stubs to key on.

  On a host the loop_host role converged, the marker file
  `LagrangeHost.Config.converged_marker/0` names exists, and every local
  Ansible run returns an error naming it (`deployment/FR-304`).

  `cmd/2` is `run("uvx", args, opts)`, passing anything but an Ansible
  run through. `ops/test/gates/local_play_test.exs` fails the suite for a test
  that reaches `uvx` any other way.
  """

  @refuse "false"
  @tools ~w(ansible ansible-playbook)

  @doc """
  Whether `args` (the arguments after `uvx`) run Ansible. Any run is treated as
  one on this machine: the inventory is a file the arguments do not show, and a
  test never has a remote host to reach.
  """
  @spec local?([String.t()]) :: boolean()
  def local?(args), do: args |> List.flatten() |> Enum.any?(&(Path.basename(&1) in @tools))

  @doc """
  Runs `command args` like `System.cmd/3`. A local Ansible run returns
  `{:error, reason}` on a converged host, is refused unless `:cd` is a scratch
  directory (the system temp directory or a `tmp` directory), and gets
  escalation turned off.
  """
  @spec run(String.t(), [String.t()], keyword()) ::
          {Collectable.t(), non_neg_integer()} | {:error, String.t()}
  def run(command, args, opts \\ []) do
    marker = LagrangeHost.Config.converged_marker()

    cond do
      not local?([command | args]) ->
        System.cmd(command, args, opts)

      File.exists?(marker) ->
        {:error,
         "#{marker} exists, so the loop_host role converged this host; " <>
           "a role test converges only a container or a scratch directory"}

      true ->
        System.cmd(command, args, guard(opts))
    end
  end

  @doc "Runs `uvx args` through `run/3`."
  @spec cmd([String.t()], keyword()) ::
          {Collectable.t(), non_neg_integer()} | {:error, String.t()}
  def cmd(args, opts \\ []), do: run("uvx", args, opts)

  @doc false
  @spec guard(keyword()) :: keyword()
  def guard(opts) do
    cd =
      Keyword.get(opts, :cd) || raise ArgumentError, "a local play needs :cd, a scratch directory"

    unless scratch?(cd),
      do: raise(ArgumentError, "a local play runs in a scratch directory, not #{cd}")

    escalation = [
      {"ANSIBLE_BECOME_EXE", @refuse},
      {"ANSIBLE_SUDO_EXE", @refuse},
      {"ANSIBLE_SU_EXE", @refuse},
      {"LAGRANGE_LOCAL_PLAY", "1"}
    ]

    Keyword.update(opts, :env, escalation, fn env ->
      keys = Enum.map(escalation, &elem(&1, 0))
      Enum.reject(env, &(elem(&1, 0) in keys)) ++ escalation
    end)
  end

  # ExUnit's `:tmp_dir` is `<package>/tmp/<module>/<test>`; the working directory
  # moves under `File.cd!/2`, so the path itself is what names it.
  defp scratch?(dir) do
    dir = Path.expand(dir)
    inside?(dir, System.tmp_dir!()) or "tmp" in Path.split(dir)
  end

  defp inside?(dir, base), do: dir != base and String.starts_with?(dir, base <> "/")
end
