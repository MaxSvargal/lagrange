defmodule LagrangeHost.HostMailRecordsTest do
  @moduledoc "`deployment/FR-365`: `mix host.mail_records` prints and checks a host's mail records."
  use ExUnit.Case, async: true

  alias LagrangeHost.MailRecords

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @key "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAhostkey"
  @other "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAotherkey"

  @public """
  lagrange._domainkey\tIN\tTXT\t( "v=DKIM1; h=sha256; k=rsa; "
  \t  "p=#{String.slice(@key, 0, 20)}"
  \t  "#{String.slice(@key, 20..-1//1)}" )  ; ----- DKIM key lagrange for demo.test
  """

  @private """
  -----BEGIN PRIVATE KEY-----
  MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQC
  -----END PRIVATE KEY-----
  """

  defp product(root) do
    File.mkdir_p!(Path.join(root, "ops/ansible/inventory"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    File.write!(Path.join(root, "ops/ansible/inventory/hosts.yml"), """
    all:
      hosts:
        prod:
          ansible_host: 203.0.113.7
          ansible_user: deploy
      children:
        platform:
          hosts:
            prod: {}
      vars:
        lagrange_mail: true
        lagrange_mail_hostname: mail.demo.test
        lagrange_products:
          - {name: demo, mail_domain: demo.test}
    """)

    LagrangeHost.load(root)
  end

  defp ssh(test) do
    fn "ssh", ["deploy@203.0.113.7", "cat", path], _opts ->
      send(test, {:read, path})

      cond do
        String.ends_with?(path, "/demo.test/lagrange.txt") -> {@public, 0}
        String.ends_with?(path, ".private") -> {@private, 0}
        true -> {"cat: #{path}: No such file or directory\n", 1}
      end
    end
  end

  defp matching(key) do
    %{
      {:txt, "demo.test"} => ["v=spf1 mx ip4:203.0.113.7 -all"],
      {:txt, "lagrange._domainkey.demo.test"} => ["v=DKIM1; k=rsa; ", "p=#{key}"],
      {:txt, "_dmarc.demo.test"} => ["v=DMARC1; p=none"],
      {:ptr, "203.0.113.7"} => ["mail.demo.test."],
      {:a, "mail.demo.test"} => ["203.0.113.7"]
    }
  end

  @tag scenario: "deployment/FR-365/S1"
  test "the records a domain needs, with no private key", %{tmp_dir: root} do
    config = product(root)

    assert {:ok, lines, failures} =
             MailRecords.check(config, root, runner: ssh(self()), resolver: %{})

    output = Enum.join(lines ++ failures, "\n")

    assert output =~ "ip4:203.0.113.7"
    assert output =~ ~s(lagrange._domainkey.demo.test  TXT "v=DKIM1; k=rsa; p=#{@key}")
    assert output =~ ~s(_dmarc.demo.test  TXT "v=DMARC1; p=none")
    assert output =~ "203.0.113.7  should name mail.demo.test"
    refute output =~ "PRIVATE KEY"

    assert_received {:read, "/etc/opendkim/keys/demo.test/lagrange.txt"}
    refute_received {:read, _private}
  end

  @tag scenario: "deployment/FR-365/S2"
  test "DNS that does not match is named, and DNS that does passes", %{tmp_dir: root} do
    config = product(root)

    stale =
      matching(@other)
      |> Map.put({:txt, "demo.test"}, ["v=spf1 mx ip4:198.51.100.1 -all"])

    assert {:ok, _lines, failures} =
             MailRecords.check(config, root, runner: ssh(self()), resolver: stale)

    assert Enum.any?(failures, &(&1 =~ "SPF demo.test" and &1 =~ "ip4:203.0.113.7"))
    assert Enum.any?(failures, &(&1 =~ "DKIM lagrange._domainkey.demo.test"))
    assert length(failures) == 2

    assert {:ok, _lines, []} =
             MailRecords.check(config, root, runner: ssh(self()), resolver: matching(@key))
  end
end
