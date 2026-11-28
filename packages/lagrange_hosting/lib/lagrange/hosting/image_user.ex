defmodule Lagrange.Hosting.ImageUser do
  @moduledoc """
  Compares the uid an image's container writes as against the uid the
  platform process runs as.

  Where the container's uid and the platform's disagree, provisioning refuses,
  naming both numbers and the remedy. Only checked on Linux. No image, no docker
  client, an image not pulled yet, or a mechanism that runs no images is `:ok`.
  """

  @doc """
  `:ok`, or the refusal to provision `image_ref` on this host.

  `nil` for an image is `:ok`: a sandbox with no image has no baked uid.
  """
  @spec check(String.t() | nil) ::
          :ok | {:error, {:sandbox_image_uid_mismatch, String.t()}}
  def check(nil), do: :ok

  def check(image_ref) when is_binary(image_ref) do
    with false <- remapped_mounts?(),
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

  defp remapped_mounts?, do: :os.type() != {:unix, :linux}

  # ⚠️ `""` is an image with no `USER`, which runs as root; a name is a uid this process
  # cannot resolve and is reported as one.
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
