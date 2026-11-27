defmodule Lagrange.Hosting.ImageUser do
  @moduledoc """
  Compares the uid an image's container writes as against the uid the
  platform process runs as.

  A sandbox's workspace is one directory with two writers: the container, and
  the platform process that stages, merges, checks out and cleans it. Where
  their uids disagree, the platform process has no permission over what the
  container wrote across the whole tree.

  `docker/Dockerfile.sandbox-fullstack` answers that with a `USER`, a fixed
  number baked into the image; the platform's uid is a fact about the host.
  This module is what happens where the two disagree: provisioning refuses,
  naming both numbers and the remedy, instead of the disagreement surfacing
  at the first merge as a permission error naming neither.

  Only checked on Linux: on macOS, Docker Desktop's VM remaps bind-mount
  ownership so the host always sees its own user, and there is no
  disagreement to refuse there.

  A rootless engine maps the container's root to the account the engine runs
  as, the platform's, and every other uid to a subordinate one. There the
  container runs as root (`container_user/1`) and there is no disagreement
  either.

  No image, no docker client, an image not pulled yet, or a mechanism that
  runs no images at all: none of these is a disagreement, and each is
  answered `:ok`. A missing image is the mechanism's failure to report a
  moment later, with the pull command in it.
  """
  @moduledoc tier: :public

  @doc """
  `:ok`, or the refusal to provision `image_ref` on this host.

  `nil` for an image is `:ok`: a sandbox with no image has no baked uid.
  """
  @spec check(String.t() | nil) ::
          :ok | {:error, {:sandbox_image_uid_mismatch, String.t()}}
  def check(nil), do: :ok

  def check(image_ref) when is_binary(image_ref) do
    with false <- remapped_mounts?(),
         false <- rootless?(),
         {:ok, image_uid} <- image_uid(image_ref),
         {:ok, platform_uid} <- platform_uid() do
      agree(image_ref, image_uid, platform_uid)
    else
      _unanswerable -> :ok
    end
  end

  @doc """
  The answer for two uids already established.

  Public, and separate from `check/1`, because `check/1` can only ever answer
  `:ok` on a host whose mounts are remapped -- so on macOS the refusal itself is
  unreachable and would be graded by nothing. This is the part a test on any
  host can put the wrong pair of numbers through.
  """
  @spec agree(String.t(), non_neg_integer(), non_neg_integer()) ::
          :ok | {:error, {:sandbox_image_uid_mismatch, String.t()}}
  def agree(_image_ref, uid, uid), do: :ok

  def agree(image_ref, image_uid, platform_uid) do
    {:error, {:sandbox_image_uid_mismatch, refusal(image_ref, image_uid, platform_uid)}}
  end

  @doc """
  The user a container of `image_ref` is created as: `"0:0"` on a rootless
  engine, so it writes the workspace as the platform's uid and reads the
  owner-only files the platform wrote there, and `nil`, the image's own
  `USER`, elsewhere.
  """
  @spec container_user(String.t() | nil) :: String.t() | nil
  def container_user(nil), do: nil

  def container_user(image_ref) when is_binary(image_ref) do
    if rootless?() and match?({:ok, _uid}, image_uid(image_ref)), do: "0:0"
  end

  defp remapped_mounts?, do: :os.type() != {:unix, :linux}

  defp rootless? do
    case docker(["info", "--format", "{{json .SecurityOptions}}"]) do
      {:ok, options} -> options =~ "name=rootless"
      :error -> false
    end
  end

  # `""` is what `docker image inspect` prints for an image with no `USER`, and
  # an image with no `USER` runs as root. `1000:1000` and `1000` are the two
  # numeric forms; a name is a uid this process cannot resolve without reading
  # the image's own `/etc/passwd`, and an unresolvable uid is reported as one
  # rather than assumed to agree.
  defp image_uid(image_ref) do
    case docker(["image", "inspect", "--format", "{{.Config.User}}", image_ref]) do
      {:ok, ""} -> {:ok, 0}
      {:ok, user} -> parse_uid(user)
      :error -> :error
    end
  end

  defp parse_uid(user) do
    case user |> String.split(":") |> hd() |> Integer.parse() do
      {uid, ""} -> {:ok, uid}
      _named -> :error
    end
  end

  defp docker(args) do
    if System.find_executable("docker") do
      case System.cmd("docker", args, stderr_to_stdout: true) do
        {output, 0} -> {:ok, String.trim(output)}
        {_output, _status} -> :error
      end
    else
      :error
    end
  end

  defp platform_uid do
    case Lagrange.Host.uid() do
      {:ok, uid} -> parse_uid(uid)
      :error -> :error
    end
  end

  defp refusal(image_ref, image_uid, platform_uid) do
    """
    #{image_ref} runs as uid #{image_uid}, and this platform process is uid #{platform_uid}.

    The sandbox's workspace is a bind mount both of them write to, so every path
    the container creates would be one this process cannot stage, merge or clean
    -- a permission error at the first checkpoint rather than here.

    Either run the platform as uid #{image_uid}, or change `USER` in
    docker/Dockerfile.sandbox-fullstack to #{platform_uid} and rebuild the image.
    """
  end
end
