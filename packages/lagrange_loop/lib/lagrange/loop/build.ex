defmodule Lagrange.Loop.Build do
  @moduledoc """
  The Lagrange commit this code was compiled from (`coding-loop/FR-10316`): the
  `HEAD` of the framework checkout its sources sit in, read at compile time and
  compiled again when that `HEAD` moves.
  """
  @moduledoc tier: :internal

  @dir __DIR__
  @commit Lagrange.Loop.Git.commit(@dir, "HEAD")

  @doc "The compiled commit; for sources outside git, what `outside_git` returns."
  @spec commit((-> String.t() | nil)) :: String.t() | nil
  if @commit do
    def commit(_outside_git \\ fn -> nil end), do: @commit
  else
    def commit(outside_git \\ fn -> nil end), do: outside_git.()
  end

  @doc false
  def __mix_recompile__?, do: Lagrange.Loop.Git.commit(@dir, "HEAD") != @commit
end
