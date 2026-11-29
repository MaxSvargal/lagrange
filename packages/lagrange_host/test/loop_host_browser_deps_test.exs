# protects: deployment/FR-498/S1 to S2, a host whose repository rows name `assets` gets the system libraries
# Playwright's chromium loads, as root in the converge and before the browser's sandbox read-back, and once they are
# installed a browser that lacks a shared library fails that read-back instead of passing it
defmodule LagrangeHost.LoopHostBrowserDepsTest do
  use ExUnit.Case, async: true

  @roles Path.join(LagrangeHost.priv(), "ansible/roles")

  defp yaml!(path), do: YamlElixir.read_from_file!(Path.join(@roles, path))

  # The libraries chrome-headless-shell missed on a fresh Ubuntu 24.04 check host, by the package that ships each.
  @missed ~w(libnspr4 libnss3 libatk1.0-0t64 libatk-bridge2.0-0t64 libxcomposite1 libxdamage1 libxfixes3
             libxrandr2 libasound2t64 libgbm1 libxkbcommon0)

  @tag scenario: "deployment/FR-498/S1"
  test "a row with assets installs the browser's system libraries before the sandbox read-back" do
    packages = yaml!("loop_host/defaults/main.yml")["lagrange_loop_browser_packages"]
    assert @missed -- packages == []

    tasks = yaml!("loop_host/tasks/browser_deps.yml")

    apt =
      Enum.find(tasks, &match?(%{"ansible.builtin.apt" => %{"name" => _}}, &1)) ||
        flunk("browser_deps.yml installs nothing with ansible.builtin.apt")

    assert apt["ansible.builtin.apt"]["name"] =~ "lagrange_loop_browser_packages"
    assert inspect(apt["when"]) =~ "lagrange_loop_browser_deps"

    fact = Enum.find(tasks, &match?(%{"ansible.builtin.set_fact" => _}, &1))
    assert fact["ansible.builtin.set_fact"]["lagrange_loop_browser_deps"] =~ "assets"

    main = yaml!("loop_host/tasks/main.yml")
    index = fn file -> Enum.find_index(main, &(&1["ansible.builtin.import_tasks"] == file)) end

    assert deps = index.("browser_deps.yml")
    assert deps < index.("apparmor_browser.yml")
  end

  @tag scenario: "deployment/FR-498/S2"
  test "with the libraries installed, a browser that lacks one fails the read-back" do
    tasks = yaml!("loop_host/tasks/apparmor_browser.yml")
    [block] = for %{"block" => block} <- tasks, do: block

    readback =
      Enum.find(block, &(&1["name"] =~ "Read-back, the browser starts")) ||
        flunk("no browser start read-back")

    that = readback["ansible.builtin.assert"]["that"]
    assert that =~ "error while loading shared libraries"
    assert that =~ ~r/not \(?lagrange_loop_browser_deps\b/
  end
end
