defmodule Gatehouse.Preflight.Mise do
  @moduledoc """
  The `mise.toml` check of `Gatehouse.Preflight`: each executable the file
  pins is installed at its pin (`testing/FR-1236`).
  """
  @moduledoc tier: :internal

  @doc "`:ok`, `{:skip, why}` or `{:gaps, [{input, fix}]}` for the pins under `root`."
  def check(root) do
    case File.read(Path.join(root, "mise.toml")) do
      {:ok, text} ->
        case text |> pins() |> Enum.flat_map(&pin_gap/1) do
          [] -> :ok
          gaps -> {:gaps, gaps}
        end

      {:error, _} ->
        {:skip, "no mise.toml"}
    end
  end

  defp pins(text) do
    text
    |> String.split(~r/^\[/m)
    |> Enum.filter(&String.starts_with?(&1, "tools]"))
    |> Enum.flat_map(&Regex.scan(~r/^\s*"?([^"=\s]+)"?\s*=\s*"([^"]+)"/m, &1))
    |> Enum.map(fn [_all, tool, version] -> {tool, version} end)
  end

  defp pin_gap({tool, pin}) do
    case installed(tool) do
      {:ok, text} ->
        version = pin |> String.split("-") |> hd()

        if String.contains?(text, version) or major_only?(text, version),
          do: [],
          else: [{"#{tool} is #{String.trim(text)}, mise.toml pins #{pin}", "mise install"}]

      :missing ->
        [{"#{tool} #{pin} is not installed", "mise install"}]
    end
  end

  # ⚠️ An OTP release that does not ship its full version is known by its major.
  defp major_only?(text, version),
    do: not String.contains?(text, ".") and String.starts_with?(version, text <> ".")

  defp installed("erlang"), do: {:ok, otp_version()}
  defp installed("elixir"), do: {:ok, System.version()}

  defp installed(tool) do
    exe = tool |> String.split(~r/[:\/]/) |> List.last()

    case System.find_executable(exe) do
      nil ->
        :missing

      path ->
        case System.cmd(path, ["--version"], stderr_to_stdout: true) do
          {out, 0} -> {:ok, out |> String.split("\n", trim: true) |> List.first("")}
          _ -> :missing
        end
    end
  rescue
    _ -> :missing
  end

  defp otp_version do
    major = to_string(:erlang.system_info(:otp_release))
    file = Path.join([:code.root_dir(), "releases", major, "OTP_VERSION"])

    case File.read(file) do
      {:ok, text} -> String.trim(text)
      _ -> major
    end
  end
end
