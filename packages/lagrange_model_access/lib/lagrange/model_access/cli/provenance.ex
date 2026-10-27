defmodule Lagrange.ModelAccess.Cli.Provenance do
  @moduledoc """
  Which binary a run executed, and whether the run agrees with it.

  Not "what were we configured to run" but "what did this run execute": a
  self-updating `~/.local/bin/claude` symlink makes those differ.
  """
  @moduledoc tier: :internal

  # The config key stays `DelegatedCli`: config and the `persistent_term` cache
  # key below are public surfaces.
  alias Lagrange.ModelAccess.Cli.Env
  alias Lagrange.ModelAccess.Cli.Events, as: Events

  @config_module Lagrange.ModelAccess.Backend.DelegatedCli

  @default_command "claude"

  @doc """
  The configured CLI executable name.
  """
  @spec command() :: String.t()
  def command do
    Lagrange.ModelAccess.Config.of(@config_module)
    |> Keyword.get(:command, @default_command)
  end

  @doc """
  The command `command/0` answers when an operator has configured none.

  Public because every fact about how the child authenticates was measured
  against `claude`; checks for another executable must not assume them.
  """
  @spec default_command() :: String.t()
  def default_command, do: @default_command

  @doc """
  Hashes the configured binary now, so the first launch does not.

  Run as a temporary task at boot so hashing does not delay the supervision
  tree. A host with no CLI gets `:unavailable` and nothing is cached.
  """
  @spec warm() :: :ok
  def warm do
    _evidence = executable_evidence()
    :ok
  end

  @doc """
  Which binary a run actually executed, as evidence rather than as a name.

  `~/.local/bin/claude` is a symlink into `versions/<v>` that self-update
  flips, and old versions stay on disk, so a stale reference keeps resolving
  silently. The run must record which binary it was.

  Identified by sha256 digest of the content, not by inode or path, which
  outlive the content. Hashing is streamed and cheap against a CLI launch.

  `:host_version` comes from the path's `versions/<v>` component and is only
  claimed, not observed. Unresolvable fields are `:unavailable`/`:unknown`
  rather than a plausible value.
  """
  @spec executable_evidence(String.t()) :: %{
          path: String.t(),
          digest: String.t() | :unavailable,
          size: non_neg_integer() | :unavailable,
          host_version: String.t() | :unknown
        }
  def executable_evidence(command \\ command()) do
    path = ExSandbox.Hardening.Confinement.resolve_executable(command)

    %{
      path: path,
      digest: file_digest(path),
      size: file_size(path),
      host_version: version_claimed_by_path(path)
    }
  end

  @doc """
  Cross-checks the binary the host resolved against the version the child itself
  reported, and raises when they disagree.

  It raises because a mismatch means everything downstream is attributed to
  the wrong program; a return value is only as loud as its caller.

  `:unverifiable` when the child reported no version (older children's init
  line has none). It is distinct from `:match` so the check never reports
  success while checking nothing.
  """
  @spec verify_executable!(map(), map()) :: :match | :unverifiable
  def verify_executable!(evidence, init_event) do
    case {evidence.host_version, child_reported_version(init_event)} do
      {host, child} when is_binary(host) and is_binary(child) ->
        if normalise_version(host) == normalise_version(child),
          do: :match,
          else: raise_version_mismatch(evidence, host, child)

      _ ->
        :unverifiable
    end
  end

  @doc """
  The version the child reported on its `system/init` event, or `:unknown`.

  Reads `"claude_code_version"` (what current children send) and the older
  `"version"`, and nothing else: a guessed field would be a plausible value
  the cross-check did not earn. Missing the current key would make every real
  invocation fail the version floor.
  """
  @spec child_reported_version(map()) :: String.t() | :unknown
  def child_reported_version(event) when is_map(event) do
    if Events.init_event?(event) do
      case Map.get(event, "claude_code_version") || Map.get(event, "version") do
        version when is_binary(version) and version != "" -> version
        _absent -> :unknown
      end
    else
      :unknown
    end
  end

  def child_reported_version(_event), do: :unknown

  # 2.1.219 is where `--forward-subagent-text` reaches nested sub-agents; an
  # older child silently drops their output from the transcript.
  @minimum_version "2.1.219"

  @doc """
  The oldest CLI this backend will launch.
  """
  @spec minimum_version() :: String.t()
  def minimum_version, do: @minimum_version

  @doc """
  What the binary on THIS node says it is, or `:unknown`.

  Runs the binary, so it is used only by the boot check, never per invocation.
  The environment is scrubbed so the answer is about the binary, not the VM's
  session. Anything but a clean exit with a version-shaped output is
  `:unknown`, which the floor treats as below it.
  """
  @spec host_cli_version() :: String.t() | :unknown
  def host_cli_version(command \\ command()) do
    scrub = Enum.map(Env.scrubbed_env_vars(), &{&1, nil})

    case System.cmd(command, ["--version"], env: scrub, stderr_to_stdout: true) do
      {output, 0} -> parse_reported_version(output)
      {_output, _status} -> :unknown
    end
  rescue
    # An unresolvable command is reported elsewhere, not as a version problem.
    ErlangError -> :unknown
  end

  # `claude --version` prints "2.1.219 (Claude Code)". Only the leading
  # version-shaped token is read; anything else is `:unknown`.
  defp parse_reported_version(output) do
    case Regex.run(~r/\b\d+\.\d+\.\d+\S*/, output) do
      [version] -> version
      nil -> :unknown
    end
  end

  @doc """
  Whether the binary on this node is at or above `minimum_version/0`.

  Absent or unparseable is below the floor.
  """
  @spec host_cli_version_meets_floor?(String.t()) :: boolean()
  def host_cli_version_meets_floor?(command \\ command()) do
    with version when is_binary(version) <- host_cli_version(command),
         {:ok, parsed} <- Version.parse(normalise_version(version)) do
      Version.compare(parsed, @minimum_version) != :lt
    else
      _absent_or_unparseable -> false
    end
  end

  @doc """
  Whether the child that sent this `system/init` is new enough to be read.

  A child that reported no version, or an unparseable one, is below the floor:
  old children send no version key, so silence and too-old are the same set.
  Without the floor a run silently loses sub-agent output.
  """
  @spec child_meets_version_floor?(map()) :: boolean()
  def child_meets_version_floor?(event) do
    with version when is_binary(version) <- child_reported_version(event),
         {:ok, parsed} <- Version.parse(normalise_version(version)) do
      Version.compare(parsed, @minimum_version) != :lt
    else
      _absent_or_unparseable -> false
    end
  end

  defp raise_version_mismatch(evidence, host, child) do
    raise ArgumentError, """
    The binary this host resolved is not the one the child reported running.

      resolved path : #{evidence.path}
      claimed by path: #{host}
      reported by child: #{child}

    This is the failure the executable evidence exists to detect: a run whose
    measurements are attributed to a version it did not execute. Nothing
    downstream can be trusted to describe the right program, so the launch stops
    here rather than producing a green result about the wrong binary.
    """
  end

  # Ignores only whitespace and a leading "v".
  defp normalise_version(version), do: version |> String.trim() |> String.trim_leading("v")

  # `…/versions/<v>` is an installer convention, hence "claimed". Otherwise
  # `:unknown`.
  defp version_claimed_by_path(path) do
    case path |> Path.split() |> Enum.reverse() do
      [version, "versions" | _] -> version
      _ -> :unknown
    end
  end

  # Cached under path plus size and mtime, never the path alone: the symlink
  # flips on self-update, and changed content changes the stamp.
  defp file_digest(path) do
    case File.stat(path) do
      {:ok, %{size: size, mtime: mtime}} -> cached_digest(path, {size, mtime})
      _ -> :unavailable
    end
  end

  defp cached_digest(path, stamp) do
    key = {@config_module, :digest, path, stamp}

    case :persistent_term.get(key, :miss) do
      :miss ->
        digest = compute_digest(path)
        # `:unavailable` is never cached: the binary may be installed later.
        if digest != :unavailable, do: :persistent_term.put(key, digest)
        digest

      digest ->
        digest
    end
  end

  # Streamed, so a large executable is not loaded whole.
  defp compute_digest(path) do
    path
    |> File.stream!(2_097_152)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
    |> then(&("sha256:" <> &1))
  rescue
    # Unreadable, never a digest of nothing that looks like evidence.
    File.Error -> :unavailable
    ErlangError -> :unavailable
  end

  defp file_size(path) do
    case File.stat(path) do
      {:ok, %{size: size}} -> size
      _ -> :unavailable
    end
  end
end
