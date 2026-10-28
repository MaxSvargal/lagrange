defmodule Gatehouse.Githooks do
  @moduledoc """
  The git hooks gatehouse ships, and pointing a checkout's `core.hooksPath`
  at them wherever the dependency resolved to.
  """

  @hooks Path.expand("../../priv/githooks", __DIR__)

  @doc "The hooks directory of the resolved `gatehouse`."
  def dir, do: @hooks

  @doc """
  Sets `root`'s `core.hooksPath` to `dir/0` unless it names a directory that
  is not a gatehouse's `priv/githooks`.
  """
  @spec install(String.t()) :: :ok | {:kept, String.t()} | :no_checkout
  def install(root) do
    case git(root, ["rev-parse", "--is-inside-work-tree"]) do
      {"true", 0} ->
        case git(root, ["config", "core.hooksPath"]) do
          {current, 0} when current != "" ->
            if current == @hooks or String.ends_with?(current, "/gatehouse/priv/githooks"),
              do: set(root),
              else: {:kept, current}

          _unset ->
            set(root)
        end

      _not_a_checkout ->
        :no_checkout
    end
  end

  defp set(root) do
    {_, 0} = git(root, ["config", "core.hooksPath", @hooks])
    :ok
  end

  defp git(root, args) do
    {out, status} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    {String.trim(out), status}
  end
end
