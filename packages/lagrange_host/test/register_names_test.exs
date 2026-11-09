defmodule LagrangeHost.RegisterNamesTest do
  @moduledoc "`deployment/FR-230/S1`: no task registers a result under a name a role default holds, since a registered fact outlives its play and shadows the default in the next one."
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  defp names(glob, regex) do
    for file <- Path.wildcard(Path.join(@root, glob)),
        [_, name] <- Regex.scan(regex, File.read!(file)),
        into: MapSet.new(),
        do: name
  end

  @tag scenario: "deployment/FR-230/S1"
  test "no registered name is a role default" do
    defaults = names("packages/*/priv/ansible/roles/*/defaults/main.yml", ~r/^([a-z_]\w*):/m)
    registered = names("packages/*/priv/ansible/roles/*/tasks/*.yml", ~r/^\s*register:\s*(\w+)/m)

    assert MapSet.size(registered) > 0
    assert MapSet.intersection(defaults, registered) |> Enum.sort() == []
  end
end
