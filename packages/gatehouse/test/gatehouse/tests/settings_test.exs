defmodule Gatehouse.Tests.SettingsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Glob
  alias Gatehouse.Tests.Settings

  test "a glob matches as Path.wildcard/1 would" do
    assert Glob.match?("{apps,libs}/*/lib/**/*.ex", "apps/a/lib/a/b.ex")
    assert Glob.match?("{apps,libs}/*/lib/**/*.ex", "libs/a/lib/b.ex")
    refute Glob.match?("{apps,libs}/*/lib/**/*.ex", "apps/a/b/lib/b.ex")
    assert Glob.match?("config/**", "config/a/b.exs")
    refute Glob.match?("config/*.exs", "config/a/b.exs")
    assert Glob.match?(["x", "test/?_test.exs"], "test/a_test.exs")
  end

  test "the app directory and test tree follow the configured depth" do
    deep = Settings.build("/r", app_depth: 2)
    flat = Settings.build("/r", [])

    assert Settings.app_dir(deep, "apps/a/test/a_test.exs") == "apps/a"
    assert Settings.app_dir(flat, "test/a_test.exs") == ""
    assert Settings.in_app("", "mix.exs") == "mix.exs"
    assert Settings.test_tree?(deep, "apps/a/test/support/case.ex")
    refute Settings.test_tree?(deep, "apps/a/test/test_helper.exs")
    assert Settings.test_tree?(flat, "test/a_test.exs")
    assert Settings.app_dir(deep, "tools/test/a_test.exs") == "tools"
    assert Settings.test_tree?(deep, "tools/test/a_test.exs")
    refute Settings.test_tree?(deep, "tools/lib/test.ex")
  end

  test "a test is excluded by the exclude globs" do
    s = Settings.build("/r", tests: ["test/**/*_test.exs"], exclude: ["test/fixtures/**"])

    assert Settings.test?(s, "test/a_test.exs")
    refute Settings.test?(s, "test/fixtures/a_test.exs")
  end

  test "the shared regex holds the shared tags, a nested mix test and machine-shared modules" do
    s =
      Settings.build("/r",
        shared_tags: [:tmp_dir],
        machine_shared: [Shop.BrowserCase, ~r/x: true/]
      )

    assert Regex.match?(s.shared, "  @moduletag :tmp_dir")
    refute Regex.match?(s.shared, "  @tag tmp_dir: false")
    assert Regex.match?(s.shared, ~s|System.cmd("mix", ["test"|)
    assert Regex.match?(s.shared, "  use Shop.BrowserCase, async: true")
    assert Regex.match?(s.shared, "x: true")
    refute Regex.match?(s.shared, "  use Shop.DataCase")
  end

  test "an unknown key is refused naming the known ones" do
    assert_raise ArgumentError, ~r/unknown keys \[:sorces\]/, fn ->
      Settings.build("/r", sorces: [])
    end
  end

  # protects: testing/FR-1838 - `retired_helpers:` is a known key that keys no test
  test "retired_helpers: is accepted and changes no test's key" do
    listed = Settings.build("/r", retired_helpers: [{"sign_in", {:call, :sign_in}, "the kit"}])
    assert listed.digest == Settings.build("/r", []).digest
  end

  # protects: testing/FR-1100 - `fixture_builders:` is a known key that keys no test
  test "fixture_builders: is accepted and changes no test's key" do
    plain = Settings.build("/r", [])
    listed = Settings.build("/r", fixture_builders: [{MyApp.Tree, :render}])
    assert listed.digest == plain.digest
    assert Settings.build("/r", item_floor: [files: 2, seconds: 5]).digest == plain.digest
    refute Settings.build("/r", serial_tags: [:db]).digest == plain.digest
  end

  # protects: testing/FR-1360 - the long-pole share is one half unless a product sets it
  test "long_pole: is a share, one half when unset, 0 off, and changes no test's key" do
    plain = Settings.build("/r", [])
    assert plain.long_pole == 0.5
    assert Settings.build("/r", long_pole: 0).long_pole === 0.0
    assert Settings.build("/r", long_pole: 0.3).long_pole == 0.3
    assert Settings.build("/r", long_pole: 0.3).digest == plain.digest

    for share <- [-0.1, -1, "0.5", nil] do
      assert_raise ArgumentError, ~r/long_pole:/, fn -> Settings.build("/r", long_pole: share) end
    end
  end
end
