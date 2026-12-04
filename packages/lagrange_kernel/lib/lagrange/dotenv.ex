defmodule Lagrange.Dotenv do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc "Reads the project's `.env` into the environment, never over a set variable (`platform/FR-227`, `platform/FR-337`)."
  @moduledoc tier: :public

  @doc "Sets each variable of the project's `.env` (the main checkout's from a worktree) that the shell has not set."
  @spec load() :: :ok
  def load do
    {loader, _binding} =
      Code.eval_file(Path.join(:code.priv_dir(:lagrange_kernel), "config/dotenv_load.exs"))

    loader.()
  end
end
