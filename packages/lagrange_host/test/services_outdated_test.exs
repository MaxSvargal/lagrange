defmodule LagrangeHost.ServicesOutdatedTest do
  @moduledoc "`deployment/FR-053`: a pin behind a newer patch is reported with its replacement lines."
  use ExUnit.Case, async: true

  alias LagrangeHost.ServicesOutdated

  @digest "sha256:" <> String.duplicate("a", 64)
  @newer_digest "sha256:" <> String.duplicate("b", 64)

  @pin %{
    "LAGRANGE_POSTGRES_VERSION" => "18.6",
    "LAGRANGE_POSTGRES_APT" => "18.6-1.pgdg24.04+2",
    "LAGRANGE_PGVECTOR_VERSION" => "0.8.7",
    "LAGRANGE_PGVECTOR_APT" => "0.8.7-1.pgdg24.04+1",
    "LAGRANGE_PGBOUNCER_VERSION" => "1.26.1",
    "LAGRANGE_PGBOUNCER_APT" => "1.26.1-1.pgdg24.04+1",
    "LAGRANGE_CADDY_VERSION" => "2.11.7",
    "LAGRANGE_CADDY_APT" => "2.11.7",
    "LAGRANGE_MISE_VERSION" => "2026.10.19",
    "LAGRANGE_MISE_APT" => "2026.10.19",
    "LAGRANGE_GARAGE_VERSION" => "v2.4.1",
    "LAGRANGE_GARAGE_SHA256" => String.duplicate("c", 64),
    "LAGRANGE_CADDY_IMAGE" => "caddy:2.11.7-alpine@" <> @digest,
    "LAGRANGE_GARAGE_IMAGE" => "dxflrs/garage:v2.4.1@" <> @digest,
    "LAGRANGE_UBUNTU_IMAGE" => "ubuntu:24.04@" <> @digest
  }

  @packages """
  Package: postgresql-18
  Version: 18.6-1.pgdg24.04+2

  Package: postgresql-18-pgvector
  Version: 0.8.7-1.pgdg24.04+1

  Package: pgbouncer
  Version: 1.26.1-1.pgdg24.04+1

  Package: mise
  Version: 2026.10.19

  Package: caddy
  Version: 2.11.8

  Package: caddy
  Version: 2.12.0
  """

  defp source(overrides \\ %{}) do
    Map.merge(
      %{
        apt: ServicesOutdated.parse_packages(@packages),
        garage: ["v2.4.1", "v2.4.2", "v2.5.0", "v2.4.2-rc1"],
        tags: fn
          "caddy", _hint -> ["2.11.7-alpine", "2.11.8-alpine", "2.11.8", "2.12.0-alpine"]
          "dxflrs/garage", _hint -> ["v2.4.1", "v2.4.2", "v2.5.0"]
        end,
        digest: fn
          "ubuntu:24.04" -> @digest
          _reference -> @newer_digest
        end,
        sha256: fn
          _version, "x86_64" -> String.duplicate("d", 64)
          _version, "aarch64" -> String.duplicate("e", 64)
        end
      },
      overrides
    )
  end

  test "a pin behind a newer patch of its series is reported with the lines that replace it" do
    findings = ServicesOutdated.check(@pin, source())

    assert Enum.map(findings, & &1.pin) |> Enum.sort() ==
             ~w(LAGRANGE_CADDY_APT LAGRANGE_CADDY_IMAGE LAGRANGE_GARAGE_IMAGE LAGRANGE_GARAGE_VERSION)

    caddy = Enum.find(findings, &(&1.pin == "LAGRANGE_CADDY_APT"))
    assert {caddy.current, caddy.newer} == {"2.11.7", "2.11.8"}
    assert caddy.lines == ["LAGRANGE_CADDY_VERSION=2.11.8", "LAGRANGE_CADDY_APT=2.11.8"]

    garage = Enum.find(findings, &(&1.pin == "LAGRANGE_GARAGE_VERSION"))

    assert garage.lines == [
             "LAGRANGE_GARAGE_VERSION=v2.4.2",
             "LAGRANGE_GARAGE_SHA256=" <> String.duplicate("d", 64),
             "LAGRANGE_GARAGE_SHA256_AARCH64=" <> String.duplicate("e", 64)
           ]
  end

  test "a pin on the newest patch of its series is not reported" do
    current = %{source() | tags: fn _repo, _hint -> [] end, garage: ["v2.4.1", "v2.5.0"]}
    packages = ServicesOutdated.parse_packages("Package: caddy\nVersion: 2.11.7\n")

    findings =
      ServicesOutdated.check(@pin, %{current | apt: %{"caddy" => ["2.11.7"] ++ packages["caddy"]}})

    assert findings == []
  end

  test "a rolling tag whose digest moved is reported" do
    findings = ServicesOutdated.check(@pin, source(%{digest: fn _reference -> @newer_digest end}))

    ubuntu = Enum.find(findings, &(&1.pin == "LAGRANGE_UBUNTU_IMAGE"))
    assert ubuntu.lines == ["LAGRANGE_UBUNTU_IMAGE=ubuntu:24.04@" <> @newer_digest]
  end

  test "the printed lines, pasted into services.env, are a pin the reader accepts" do
    findings = ServicesOutdated.check(@pin, source())
    report = ServicesOutdated.render(findings)
    [_, pasted] = String.split(report, "Replace in services.env:\n")

    updated = Map.merge(@pin, ServicesOutdated.parse(pasted))

    assert updated["LAGRANGE_CADDY_APT"] == "2.11.8"
    assert updated["LAGRANGE_GARAGE_VERSION"] == "v2.4.2"
    assert updated["LAGRANGE_CADDY_IMAGE"] == "caddy:2.11.8-alpine@" <> @newer_digest
    assert report =~ "LAGRANGE_CADDY_APT is 2.11.7; 2.11.8 is out"
  end

  test "a product's file naming a few pins compares only those" do
    pin = %{"LAGRANGE_CADDY_APT" => "2.11.7", "LAGRANGE_CADDY_VERSION" => "2.11.7"}

    assert [%{pin: "LAGRANGE_CADDY_APT"}] = ServicesOutdated.check(pin, source())
  end

  test "an image on a tag without a version is compared by its digest" do
    pin = %{"LAGRANGE_TOOL_IMAGE" => "tool:latest@" <> @digest}

    assert [%{pin: "LAGRANGE_TOOL_IMAGE", lines: lines}] = ServicesOutdated.check(pin, source())
    assert lines == ["LAGRANGE_TOOL_IMAGE=tool:latest@" <> @newer_digest]
  end

  test "parse keeps the LAGRANGE_ pins, without comments or trailing blanks" do
    text = "# LAGRANGE_NOTE=no\nLAGRANGE_CADDY_APT=2.11.7  \nOTHER_CADDY_APT=1.0\n\nOTHER=1\n"

    assert ServicesOutdated.parse(text) == %{"LAGRANGE_CADDY_APT" => "2.11.7"}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "read merges the product's file over the framework's", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "deps/lagrange"))

    File.write!(
      Path.join(root, "deps/lagrange/services.env"),
      "LAGRANGE_CADDY_APT=2.11.7\nLAGRANGE_MISE_APT=2026.10.23\n"
    )

    File.write!(Path.join(root, "services.env"), "LAGRANGE_CADDY_APT=2.11.8\n")

    assert ServicesOutdated.read(root) == %{
             "LAGRANGE_CADDY_APT" => "2.11.8",
             "LAGRANGE_MISE_APT" => "2026.10.23"
           }
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "read names AXONN_ pins it does not read", %{tmp_dir: root} do
    File.write!(Path.join(root, "services.env"), "AXONN_CADDY_APT=2.11.7\n")

    assert ExUnit.CaptureIO.capture_io(:stderr, fn ->
             assert ServicesOutdated.read(root) == %{}
           end) =~ "AXONN_* pins are not read"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the task refuses a file with no LAGRANGE_ pin before asking upstream", %{tmp_dir: root} do
    path = Path.join(root, "services.env")
    File.write!(path, "OTHER_CADDY_APT=2.11.7\n")

    assert_raise Mix.Error, ~r/no LAGRANGE_\* pin in .*services\.env/, fn ->
      Mix.Tasks.Services.Outdated.run(["--pin", path])
    end
  end
end
