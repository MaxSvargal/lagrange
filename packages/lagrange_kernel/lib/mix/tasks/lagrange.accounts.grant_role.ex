defmodule Mix.Tasks.Lagrange.Accounts.GrantRole do
  use Boundary, classify_to: Lagrange.Accounts
  @shortdoc "Grants or revokes a user's platform role"

  @moduledoc """
  Sets a user's platform role, audited in
  `Lagrange.Accounts.Event`:

      mix lagrange.accounts.grant_role person@example.com curator
      mix lagrange.accounts.grant_role person@example.com none

  The only way to grant a role; no web-reachable action can. A release has no
  Mix, so it runs `Lagrange.Platform.Release.grant_role/2` instead. The role is read from
  the stored row on each request, so a revocation lands on the person's next
  click without signing them out.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([email, role]) do
    result =
      Lagrange.Platform.Release.run_operator(fn ->
        Lagrange.Accounts.PlatformRoles.set(email, role)
      end)

    case Lagrange.Platform.Release.grant_role_message(email, role, result) do
      {:ok, line} ->
        Mix.shell().info(line)

      {:error, line} ->
        Mix.shell().error(line)
        exit({:shutdown, 1})
    end
  end

  def run(_args), do: Mix.raise("usage: mix lagrange.accounts.grant_role <email> <curator|none>")
end
