defmodule Gatehouse.CopiesTest do
  @moduledoc "The copies check, `platform/FR-264`."
  use ExUnit.Case, async: true

  alias Gatehouse.Copies

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @approve """
  defmodule Gatehouse.OpenSpec.Approve do
    @moduledoc "Approves an OpenSpec change."
    @moduledoc tier: :public
    alias Gatehouse.Finding

    def run(change, opts) do
      root = Keyword.get(opts, :root, ".")
      path = Path.join([root, "openspec/changes", change, "tasks.md"])
      if File.exists?(path), do: {:ok, path}, else: {:error, "no change \#{change}"}
    end

    def status(text), do: text |> String.split("\\n") |> Enum.find_value(&parse_status/1)

    def finding(change, message), do: %Finding{rule: "approve", file: change, message: message}

    defp parse_status("status: " <> value), do: String.trim(value)
    defp parse_status(_line), do: nil
  end
  """

  @extension """
  defmodule Lagrange.Extension do
    @moduledoc tier: :extension
    @callback routes() :: term()
    @callback queues() :: list()
  end
  """

  defp platform(dir, files \\ %{}) do
    root = Path.join(dir, "deps/platform")

    for {rel, body} <-
          Map.merge(
            %{
              "api.snapshot" => "",
              "lib/approve.ex" => @approve,
              "lib/extension.ex" => @extension
            },
            files
          ) do
      put(root, rel, body)
    end

    root
  end

  defp product(dir, files) do
    root = Path.join(dir, "product")
    for {rel, body} <- files, do: put(root, rel, body)
    root
  end

  defp put(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(root, platform),
    do: Copies.findings(root, packages: [platform], base: :all, today: ~D[2026-11-20])

  @tag scenario: "platform/FR-264/S1"
  test "a copied platform module is a finding", %{tmp_dir: dir} do
    platform = platform(dir)

    root =
      product(dir, %{
        "lib/fixture/approve.ex" => """
        defmodule Fixture.Approve do
          def run(name, options) do
            base = Keyword.get(options, :root, ".")
            file = Path.join([base, "openspec/changes", name, "tasks.md"])
            if File.exists?(file), do: {:ok, file}, else: {:error, "no change \#{name}"}
          end

          def status(body), do: body |> String.split("\\n") |> Enum.find_value(&read/1)

          def finding(name, text), do: %Gatehouse.Finding{rule: "approve", file: name, message: text}

          defp read("status: " <> value), do: String.trim(value)
          defp read(_line), do: nil
        end
        """
      })

    assert [finding] = findings(root, platform)
    assert finding.file == "lib/fixture/approve.ex"
    assert finding.message =~ "Fixture.Approve"
    assert finding.message =~ "Gatehouse.OpenSpec.Approve"
    assert finding.message =~ "mix gatehouse.tier --points"
  end

  test "a copy under other function names is found by its bodies", %{tmp_dir: dir} do
    platform = platform(dir)

    root =
      product(dir, %{
        "lib/fixture/gate.ex" => """
        defmodule Fixture.Gate do
          alias Gatehouse.Finding

          def open(name, options) do
            base = Keyword.get(options, :root, ".")
            file = Path.join([base, "openspec/changes", name, "tasks.md"])
            if File.exists?(file), do: {:ok, file}, else: {:error, "no change \#{name}"}
          end

          def state(body), do: body |> String.split("\\n") |> Enum.find_value(&parse_status/1)

          def report(name, text), do: %Finding{rule: "approve", file: name, message: text}

          defp parse_status("status: " <> value), do: String.trim(value)
          defp parse_status(_line), do: nil
        end
        """
      })

    assert [finding] = findings(root, platform)
    assert finding.message =~ "Fixture.Gate copies Gatehouse.OpenSpec.Approve (function bodies)"
  end

  @tag scenario: "platform/FR-264/S2"
  test "a module under a platform namespace is a finding", %{tmp_dir: dir} do
    platform = platform(dir)

    root =
      product(dir, %{
        "lib/patched.ex" => """
        defmodule Lagrange.Extension.Patched do
          def routes, do: nil
        end
        """
      })

    assert [finding] = findings(root, platform)
    assert finding.file == "lib/patched.ex"
    assert finding.message =~ "platform namespace Lagrange.Extension;"
  end

  @tag scenario: "platform/FR-264/S3"
  test "a contribution is not a copy", %{tmp_dir: dir} do
    platform = platform(dir)

    root =
      product(dir, %{
        "lib/fixture/contributor.ex" => """
        defmodule Fixture.Contributor do
          @behaviour Lagrange.Extension

          @impl true
          def routes, do: nil

          @impl true
          def queues, do: [approve: 1]

          def run(change, opts), do: Gatehouse.OpenSpec.Approve.run(change, opts)
          def status(text), do: Gatehouse.OpenSpec.Approve.status(text)
          def finding(change, message), do: Gatehouse.OpenSpec.Approve.finding(change, message)
        end
        """
      })

    assert findings(root, platform) == []
  end

  test "a product file that replaces a platform file is a finding", %{tmp_dir: dir} do
    platform = platform(dir, %{"priv/hooks/guard.sh" => "#!/bin/sh\nexit 0\n"})
    root = product(dir, %{"priv/hooks/guard.sh" => "#!/bin/sh\nexit 0\n"})

    assert [finding] = findings(root, platform)
    assert finding.file == "priv/hooks/guard.sh"
    assert finding.message =~ "replaces platform's priv/hooks/guard.sh"
  end

  test "platform/FR-264: a product file reached through a symlink into the platform replaces nothing",
       %{tmp_dir: dir} do
    platform =
      platform(dir, %{
        "priv/hooks/guard.sh" => "#!/bin/sh\nexit 0\n",
        "priv/schemas/lagrange/schema.yaml" => "name: lagrange\n"
      })

    root = product(dir, %{"README.md" => "product\n"})
    File.mkdir_p!(Path.join(root, "priv/hooks"))
    File.ln_s!(Path.join(platform, "priv/hooks/guard.sh"), Path.join(root, "priv/hooks/guard.sh"))
    File.mkdir_p!(Path.join(root, "schemas"))
    File.ln_s!(Path.join(platform, "priv/schemas/lagrange"), Path.join(root, "schemas/lagrange"))

    assert findings(root, platform) == []
  end

  @passkeys """
  defmodule LagrangeWeb.Live.PasskeysLive do
    @moduledoc "Lists a person's passkeys."
    @moduledoc tier: :public
    use Phoenix.LiveView

    @impl true
    def mount(_params, session, socket), do: {:ok, assign(socket, :user, session["user"])}

    @impl true
    def render(assigns), do: ~H"<ul :for={key <- @keys}><li>{key.name}</li></ul>"

    @impl true
    def handle_event("remove", %{"id" => id}, socket), do: {:noreply, remove(socket, id)}
    def handle_event("add", _params, socket), do: {:noreply, push_event(socket, "add", %{})}

    def keys(socket), do: socket.assigns.keys
    def count(socket), do: length(keys(socket))

    defp remove(socket, id), do: update(socket, :keys, &Enum.reject(&1, fn key -> key.id == id end))
  end
  """

  @drain """
  defmodule Lagrange.Platform.Drain do
    @moduledoc "Drains the node before a deploy."
    @moduledoc tier: :public
    use GenServer

    def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)
    def init(opts), do: {:ok, %{draining: Keyword.get(opts, :draining, false)}}
    def handle_info(:drain, state), do: {:noreply, %{state | draining: true}}
    def handle_call(:draining?, _from, state), do: {:reply, state.draining, state}
  end
  """

  test "platform/FR-264: a LiveView sharing only its callbacks with a platform LiveView is not a copy",
       %{tmp_dir: dir} do
    platform = platform(dir, %{"lib/passkeys_live.ex" => @passkeys})

    root =
      product(dir, %{
        "lib/fixture_web/gallery_live.ex" => """
        defmodule FixtureWeb.GalleryLive do
          use FixtureWeb, :live_view

          def mount(_params, _session, socket), do: {:ok, stream(socket, :clips, [])}
          def render(assigns), do: ~H"<div id='gallery' phx-update='stream'></div>"
          def handle_event("open", %{"clip" => clip}, socket), do: {:noreply, push_navigate(socket, to: clip)}
        end
        """
      })

    assert findings(root, platform) == []
  end

  test "platform/FR-264: a GenServer sharing only its callbacks and start_link with a platform GenServer is not a copy",
       %{tmp_dir: dir} do
    platform = platform(dir, %{"lib/drain.ex" => @drain})

    root =
      product(dir, %{
        "lib/fixture/cache.ex" => """
        defmodule Fixture.Cache do
          use GenServer

          def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

          @impl GenServer
          def init(_opts), do: {:ok, %{}}

          @impl GenServer
          def handle_info({:expire, key}, state), do: {:noreply, Map.delete(state, key)}

          @impl GenServer
          def handle_call({:get, key}, _from, state), do: {:reply, Map.get(state, key), state}
        end
        """
      })

    assert findings(root, platform) == []
  end

  test "platform/FR-264: copied callback bodies still make a copy", %{tmp_dir: dir} do
    platform =
      platform(dir, %{
        "lib/passkeys_live.ex" => @passkeys
      })

    root =
      product(dir, %{
        "lib/fixture_web/keys_live.ex" => """
        defmodule FixtureWeb.KeysLive do
          use FixtureWeb, :live_view

          def mount(_params, session, socket), do: {:ok, assign(socket, :user, session["user"])}
          def handle_event("remove", %{"id" => key}, socket), do: {:noreply, remove(socket, key)}
          def handle_event("add", _params, socket), do: {:noreply, push_event(socket, "add", %{})}

          def title, do: "Keys"
          def path, do: "/keys"
          def icon, do: "key"

          defp remove(socket, id), do: socket |> update(:keys, &Enum.drop(&1, id))
        end
        """
      })

    assert [finding] = findings(root, platform)

    assert finding.message =~
             "FixtureWeb.KeysLive copies LagrangeWeb.Live.PasskeysLive (function bodies)"
  end
end
