defmodule LagrangeHost.MailSmarthostRenderTest do
  @moduledoc "`deployment/FR-368/S4`: `main.cf` carries the smarthost login only when a host sets one."
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "mail")

  defp relay_line(dir, name, relayhost, extra) do
    dir
    |> render(name, ["lagrange_mail_relayhost=" <> relayhost] ++ extra)
    |> String.split("\n")
    |> Enum.find(&String.starts_with?(&1, "relayhost ="))
  end

  defp render(dir, name, extra) do
    dest = Path.join(dir, name)

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [
          Path.join(@role, "templates/main.cf.j2"),
          dest,
          "@" <> Path.join(@role, "defaults/main.yml"),
          "lagrange_mail_hostname=mail.test",
          "lagrange_mail_relayhost=[smtp.relay.test]:587"
        ] ++ extra,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end

  @tag scenario: "deployment/FR-368/S4"
  test "a host with no login renders no smtp_sasl line and the relay's own TLS level", %{
    tmp_dir: dir
  } do
    text = render(dir, "plain.cf", [])

    refute text =~ "smtp_sasl"
    refute text =~ "smtp_tls_security_level = encrypt"
    assert text =~ "smtp_tls_security_level = may"
    assert text =~ "relayhost = [smtp.relay.test]:587"

    assert String.ends_with?(
             text,
             "milter_protocol = 6\n\nsmtp_tls_security_level = may\nsmtp_tls_CApath = /etc/ssl/certs\n"
           )
  end

  test "a login on a relay with no port dials 587, and a named port is kept", %{tmp_dir: dir} do
    login = ["lagrange_mail_smarthost_login=apikey"]

    assert relay_line(dir, "a.cf", "[smtp.relay.test]", login) ==
             "relayhost = [smtp.relay.test]:587"

    assert relay_line(dir, "b.cf", "[smtp.relay.test]:2525", login) ==
             "relayhost = [smtp.relay.test]:2525"

    assert relay_line(dir, "c.cf", "[smtp.relay.test]", []) == "relayhost = [smtp.relay.test]"
  end

  @tag scenario: "deployment/FR-368/S4"
  test "a host with a login renders the SASL block and encrypted delivery", %{tmp_dir: dir} do
    text = render(dir, "login.cf", ["lagrange_mail_smarthost_login=apikey"])

    assert text =~ "smtp_sasl_auth_enable = yes"
    assert text =~ "smtp_sasl_security_options = noanonymous"
    assert text =~ "smtp_sasl_password_maps = hash:/etc/postfix/sasl_passwd"
    assert text =~ "smtp_tls_security_level = encrypt"
    refute text =~ "smtp_tls_security_level = may"
    refute text =~ "apikey"
  end
end
