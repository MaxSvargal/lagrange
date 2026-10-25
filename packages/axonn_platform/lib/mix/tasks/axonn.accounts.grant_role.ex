defmodule Mix.Tasks.Axonn.Accounts.GrantRole do
  use Boundary, classify_to: Axonn.Accounts
  @shortdoc "Grants or revokes a user's platform role"

  @moduledoc """
  Sets a user's platform role, audited in
  `Axonn.Accounts.Event`:

      mix axonn.accounts.grant_role person@example.com curator
      mix axonn.accounts.grant_role person@example.com none

  The only way to grant a role; no web-reachable action can. A release has no
  Mix, so it runs `Axonn.Platform.Release.grant_role/2` instead. The role is read from
  the stored row on each request, so a revocation lands on the person's next
  click without signing them out.
  """
  use Mix.Task

  @requirements ["axonn.headless", "app.start"]

  @impl Mix.Task
  def run([email, role]) do
    result = Axonn.Platform.Release.run_operator(fn -> Axonn.Accounts.PlatformRoles.set(email, role) end)

    case Axonn.Platform.Release.grant_role_message(email, role, result) do
      {:ok, line} ->
        Mix.shell().info(line)

      {:error, line} ->
        Mix.shell().error(line)
        exit({:shutdown, 1})
    end
  end

  def run(_args), do: Mix.raise("usage: mix axonn.accounts.grant_role <email> <curator|none>")
end
