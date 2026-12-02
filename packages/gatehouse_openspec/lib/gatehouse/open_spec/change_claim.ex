defmodule Gatehouse.OpenSpec.ChangeClaim do
  @moduledoc """
  Refreshes the claim on a change, `refs/claims/<change>` on the claims
  remote, that the branch checked out at a checkout holds
  (`coding-loop/FR-344`, `coding-loop/FR-611`): the ref is replaced under its
  lease with the same holder and checkout, the time now, the branch's
  commit as `head` and the claim's `base` kept. `take/3` takes the claim
  for that branch before a task commit (`coding-loop/FR-515`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{IdClaims, Metadata}

  @prefix "refs/claims/"

  @doc "`:ok` when refreshed, `:none` when the branch holds no claim on `change`, `:error` when the remote refused."
  @spec refresh(Path.t(), String.t()) :: :ok | :none | :error
  def refresh(root, change) do
    with remote when is_binary(remote) <- IdClaims.remote(root),
         {:ok, branch} <- git(root, ["symbolic-ref", "--short", "HEAD"]),
         %{branch: ^branch} = info <- IdClaims.info(root, remote, change, @prefix),
         {:ok, head} <- git(root, ["rev-parse", "HEAD"]) do
      fields = [checkout: info.root || "", head: head, base: info.base || head]

      case IdClaims.replace(root, remote, change, branch, info.sha, @prefix, fields) do
        :ok -> :ok
        _ -> :error
      end
    else
      _ -> :none
    end
  end

  @doc """
  Takes the claim on an approved `change` for the branch checked out
  before its task commit (`coding-loop/FR-515`): `:ok` when taken, already
  held by that branch, the change is not approved, or the clone has no
  claims remote; `{:error, reason}` naming the holder when another holds
  it, when HEAD names no branch, or when the remote does not answer.
  `openspec` is the OpenSpec root relative to `root`.
  """
  @spec take(Path.t(), String.t(), String.t()) :: :ok | {:error, String.t()}
  def take(root, openspec, change) do
    with true <- approved?(Path.join([root, openspec, "changes", change, ".openspec.yaml"])),
         remote when is_binary(remote) <- IdClaims.remote(root) do
      case git(root, ["symbolic-ref", "--short", "HEAD"]) do
        {:ok, branch} -> take(root, remote, change, branch)
        :error -> {:error, "no claim taken: HEAD names no branch"}
      end
    else
      _ -> :ok
    end
  end

  defp take(root, remote, change, branch) do
    case IdClaims.claim(root, remote, change, branch, @prefix) do
      :ok ->
        :ok

      :error ->
        {:error, "no claim taken: remote did not answer"}

      :taken ->
        case IdClaims.info(root, remote, change, @prefix) do
          %{branch: ^branch} -> :ok
          %{branch: other, host: host} -> {:error, "#{change} is claimed by #{other} on #{host}"}
          nil -> {:error, "no claim taken: remote did not answer"}
        end
    end
  end

  defp approved?(path) do
    with {:ok, text} <- File.read(path),
         {:ok, metadata} <- Metadata.parse(text) do
      Metadata.text(metadata, "status") in ["approved", "in-progress"]
    else
      _ -> false
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
