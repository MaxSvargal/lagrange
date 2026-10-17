defmodule Axonn.Accounts.IdentityBaseUrlConfigTest do
  @moduledoc """
  Where a dev machine's confirmation links point (`deliver-identity-mail-through-unisender`
  task 4b.1).

  ## Why config is read from disk rather than from `Application`

  The running test node is `:test`, so `Application.get_env(:axonn, :identity_base_url)`
  answers what `config/test.exs` decided and can say nothing about dev. These
  tests evaluate the dev files themselves with `Config.Reader`, which is the
  only way to grade a branch this environment never takes.
  """
  # keep:system-env -- the OS environment is one per node
  use ExUnit.Case, async: false
  # guards: unstated -- dev identity links point at the local host unless IDENTITY_BASE_URL is set

  @variable "IDENTITY_BASE_URL"

  defp repo_root, do: Path.expand("../../../../..", __DIR__)

  defp dev_config(file, environment) do
    previous = System.get_env(@variable)

    try do
      case environment do
        nil -> System.delete_env(@variable)
        value -> System.put_env(@variable, value)
      end

      Config.Reader.read!(Path.join(repo_root(), file), env: :dev, target: :host)
    after
      case previous do
        nil -> System.delete_env(@variable)
        value -> System.put_env(@variable, value)
      end
    end
  end

  defp base_url(config), do: get_in(config, [:axonn, :identity_base_url])

  describe "config/dev.exs" do
    test "🔒 dev identity links point at https://axonn.local" do
      assert base_url(dev_config("config/dev.exs", nil)) == "https://axonn.local",
             """
             Task 4b.1: the operator's answer is that local development is
             `https://axonn.local`, matching production's `https://axonn.io` in
             everything but the host.
             """
    end
  end

  describe "config/runtime.exs in :dev" do
    test "🔒 an exported IDENTITY_BASE_URL wins over the compiled default" do
      config = dev_config("config/runtime.exs", "http://localhost:4000")

      assert base_url(config) == "http://localhost:4000",
             """
             ⚠️ `axonn.local` resolves nowhere this repository controls. A machine
             without the hosts entry and the Caddy route must be able to export
             `#{@variable}` and get working links, rather than edit tracked config.
             """
    end

    test "🔒 an unset or blank variable leaves config/dev.exs alone" do
      refute base_url(dev_config("config/runtime.exs", nil))

      refute base_url(dev_config("config/runtime.exs", "   ")),
             """
             A leftover `#{@variable}=` in a `.env` is not an instruction to mail
             links to the empty host. Blank must fall through to `config/dev.exs`.
             """
    end
  end
end
