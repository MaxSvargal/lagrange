defmodule LagrangeHost.BaseLogrotateTest do
  @moduledoc "The base role bounds the files rsyslog writes beside the journal (`deployment/FR-019`)."
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "base")

  test "rsyslog's files are rotated by size and compressed" do
    stanza = File.read!(Path.join(@role, "files/logrotate-rsyslog"))

    assert stanza =~ "/var/log/syslog"
    assert stanza =~ ~r/^\s+maxsize 100M$/m
    assert stanza =~ ~r/^\s+rotate 4$/m
    assert stanza =~ ~r/^\s+compress$/m
  end

  test "the journal tasks install it over the package's own" do
    tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/journal.yml"))

    assert Enum.any?(tasks, fn
             %{"ansible.builtin.copy" => %{"src" => "logrotate-rsyslog", "dest" => dest}} ->
               dest == "/etc/logrotate.d/rsyslog"

             _task ->
               false
           end)
  end
end
