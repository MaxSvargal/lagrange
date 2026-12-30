defmodule Gatehouse.ConfigKnobsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config

  @packages Path.expand("../../..", __DIR__)
  @set_for_children ~w(GATEHOUSE_CODE_LINKS GATEHOUSE_CODE_LINKS_ROOT GATEHOUSE_HANDBACK GATEHOUSE_HEAVY_NO_ROOM GATEHOUSE_IN_HOOK
                        GATEHOUSE_MUTANT GATEHOUSE_PREPARE_WAIT GATEHOUSE_TIER_SCENARIOS)
  @loaded_alone ["gatehouse/lib/gatehouse/mutation/catch.ex"]

  defp sources do
    for package <- ~w(gatehouse gatehouse_openspec),
        file <- Path.wildcard(Path.join([@packages, package, "lib", "**", "*.ex"])),
        do: {Path.relative_to(file, @packages), File.read!(file)}
  end

  defp standalone do
    for file <- Path.wildcard(Path.join([@packages, "gatehouse", "priv", "mix", "*.exs"])),
        do: {Path.relative_to(file, @packages), File.read!(file)}
  end

  test "every GATEHOUSE_ name the library, a standalone catch.ex or a priv/mix script reads is a row" do
    held = MapSet.new(Config.knobs(), & &1.name)

    missing =
      for {file, text} <- sources() ++ standalone(),
          [name] <- Regex.scan(~r/"(GATEHOUSE_[A-Z][A-Z0-9_]*)"/, text, capture: :all_but_first),
          name not in @set_for_children,
          name not in held,
          do: "#{name} in #{file}"

    assert missing == []
  end

  test "no file reads a GATEHOUSE_ variable past Gatehouse.Config.env/1" do
    direct =
      for {file, text} <- sources(),
          attrs = attributes(text),
          file not in @loaded_alone,
          [_, arg] <- Regex.scan(~r/System\.(?:get_env|fetch_env!?)\(\s*([^,)]+)/, text),
          arg = String.trim(arg),
          String.starts_with?(arg, "\"GATEHOUSE_") or arg in attrs,
          do: "#{arg} in #{file}"

    assert direct == []
  end

  test "env/1 raises naming the table for a GATEHOUSE_ name it does not hold" do
    assert_raise ArgumentError, ~r/knob table/, fn -> Config.env("GATEHOUSE_HEAPCAP") end
    assert Config.env("GATEHOUSE_HEAP_CAP") == nil or is_binary(Config.env("GATEHOUSE_HEAP_CAP"))
    assert Config.env("HOME")
  end

  defp attributes(text),
    do: for([_, name] <- Regex.scan(~r/@(\w+)\s+"GATEHOUSE_/, text), do: "@" <> name)
end
