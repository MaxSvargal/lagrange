defmodule Lagrange.ModelAccess.Cli.SettingSourcesTest do
  # guards: :delegated_cli loads no settings unless a caller names their
  # sources, and a caller in a product's checkout can load its project's.
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Args

  @tag subject: "Lagrange.ModelAccess.Cli.Args/default-loads-no-settings"
  test "the default loads no settings" do
    assert sources(Args.pinned_config_args([])) == ""
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Args/caller-setting-sources-reach-cli"
  test "a caller's setting sources reach the CLI" do
    assert sources(Args.pinned_config_args(setting_sources: "project")) == "project"
  end

  defp sources(args) do
    i = Enum.find_index(args, &(&1 == "--setting-sources"))
    Enum.at(args, i + 1)
  end
end
