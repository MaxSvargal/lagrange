defmodule Lagrange.Loop.ServiceUnit do
  @moduledoc """
  The OS service that keeps the loop running on a host (`coding-loop/FR-141`):
  for the profile's `service`, a `launchd` user agent or a `systemd` user
  unit whose command is the toolchain's `mix lagrange.loop watch`
  (`coding-loop/FR-2228`) in the checkout, with
  only `MIX_ENV`, `PATH` and `LAGRANGE_LOOP_HOST` in its environment plus
  the operator's environment file for the agent CLI's credentials. It
  writes the unit and says how to enable it; it never enables it.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.HostProfile

  @args ["lagrange.loop", "watch"]

  @doc """
  Writes the unit of `profile` and returns the lines `setup` prints. The
  unit's `mix` is the one in the `bin` directory of the Elixir whose
  `lib/elixir` is `elixir_lib` (the running one), never a `mix` found on
  `PATH`, where a loop host's `lagrange-mix` comes first; its `PATH` is
  `env`'s with that directory appended when missing, and its home
  `env`'s `HOME`; the environment file is `~/.config/lagrange/loop.env`.
  """
  @spec write(HostProfile.t(), %{String.t() => String.t()}, Path.t()) ::
          {:ok, Path.t() | nil, [String.t()]} | {:error, String.t()}
  def write(profile, env, elixir_lib \\ to_string(:code.lib_dir(:elixir)))

  def write(%HostProfile{service: :none}, _env, _elixir_lib) do
    {:ok, nil,
     [
       "service: none; no unit written",
       "keep the loop running with: mix lagrange.loop watch --detach"
     ]}
  end

  def write(%HostProfile{} = profile, env, elixir_lib) do
    home = env["HOME"] || System.user_home!()
    path = env["PATH"] || ""
    env_file = Path.join([home, ".config", "lagrange", "loop.env"])

    with {:ok, mix} <- mix(elixir_lib) do
      bin = Path.dirname(mix)

      unit = %{
        name: name(profile),
        checkout: profile.checkout,
        command: [mix | @args],
        env: [
          {"MIX_ENV", "dev"},
          {"PATH", with_dir(path, bin)},
          {"LAGRANGE_LOOP_HOST", profile.path}
        ],
        env_file: env_file
      }

      {file, body, enable} = render(profile.service, home, unit)
      File.mkdir_p!(Path.dirname(file))
      File.write!(file, body)

      {:ok, file,
       ["wrote the #{profile.service} unit #{file}", "enable it with: #{enable}"] ++
         note(profile.service, env_file)}
    end
  end

  @doc """
  The `mix` of the `bin` directory of the Elixir whose `lib/elixir` is
  `elixir_lib` (the running one) when an `elixir` is beside it
  (`coding-loop/FR-2228`, `coding-loop/FR-2236`), else the error naming
  that directory.
  """
  @spec mix(Path.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def mix(elixir_lib \\ to_string(:code.lib_dir(:elixir))) do
    bin = Path.expand("../../bin", elixir_lib)
    mix = Path.join(bin, "mix")

    if executable?(mix) and executable?(Path.join(bin, "elixir")) do
      {:ok, mix}
    else
      {:error,
       "no `mix` and `elixir` in #{bin}, the bin directory of the running Elixir; " <>
         "no unit written: the unit runs the toolchain's mix, never one found on PATH"}
    end
  end

  defp with_dir(path, dir) do
    dirs = String.split(path, ":", trim: true)
    Enum.join(if(dir in dirs, do: dirs, else: dirs ++ [dir]), ":")
  end

  defp executable?(file) do
    case File.stat(file) do
      {:ok, %File.Stat{type: :regular, mode: mode}} -> Bitwise.band(mode, 0o111) != 0
      _ -> false
    end
  end

  @doc "The unit's name for `profile`: one per checkout on the host."
  @spec name(HostProfile.t()) :: String.t()
  def name(profile), do: "lagrange-loop-" <> slug(Path.basename(profile.checkout))

  @doc """
  The service unit this process runs in, without `.service`, read from
  `cgroup` (default `/proc/self/cgroup`); nil outside one (`coding-loop/FR-10317`).
  """
  @spec own(Path.t()) :: String.t() | nil
  def own(cgroup \\ "/proc/self/cgroup") do
    with {:ok, text} <- File.read(cgroup),
         [_, unit] <- Regex.run(~r/\/([^\/\s]+)\.service\s*$/, text) do
      unit
    else
      _ -> nil
    end
  end

  defp slug(text), do: String.replace(text, ~r/[^A-Za-z0-9_-]+/, "-")

  defp render(:systemd, home, unit) do
    path = Path.join([home, ".config", "systemd", "user", unit.name <> ".service"])

    body = """
    [Unit]
    Description=Lagrange loop of #{unit.checkout}
    After=network-online.target

    [Service]
    Type=simple
    UMask=0002
    WorkingDirectory=#{unit.checkout}
    #{Enum.map_join(unit.env, "\n", fn {k, v} -> "Environment=\"#{k}=#{v}\"" end)}
    EnvironmentFile=-#{unit.env_file}
    ExecStart=#{Enum.join(unit.command, " ")}
    Restart=on-failure
    RestartSec=30

    [Install]
    WantedBy=default.target
    """

    enable =
      "systemctl --user daemon-reload && systemctl --user enable --now #{unit.name}.service"

    {path, body, enable}
  end

  defp render(:launchd, home, unit) do
    label = "dev.lagrange." <> unit.name
    path = Path.join([home, "Library", "LaunchAgents", label <> ".plist"])
    log = Path.join([home, "Library", "Logs", label <> ".log"])

    body = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key>
      <string>#{xml(label)}</string>
      <key>ProgramArguments</key>
      <array>
    #{Enum.map_join(unit.command, "\n", &"    <string>#{xml(&1)}</string>")}
      </array>
      <key>WorkingDirectory</key>
      <string>#{xml(unit.checkout)}</string>
      <key>EnvironmentVariables</key>
      <dict>
    #{Enum.map_join(unit.env, "\n", fn {k, v} -> "    <key>#{k}</key>\n    <string>#{xml(v)}</string>" end)}
      </dict>
      <key>KeepAlive</key>
      <dict>
        <key>SuccessfulExit</key>
        <false/>
      </dict>
      <key>RunAtLoad</key>
      <true/>
      <key>StandardOutPath</key>
      <string>#{xml(log)}</string>
      <key>StandardErrorPath</key>
      <string>#{xml(log)}</string>
    </dict>
    </plist>
    """

    {path, body, "launchctl bootstrap gui/$(id -u) #{path}"}
  end

  defp note(:systemd, env_file),
    do: [
      "the unit starts on the agent CLI's own sign-in; to use a token instead, put it in #{env_file} (CLAUDE_CODE_OAUTH_TOKEN=...), mode 600",
      "keep the user's services running after logout with: loginctl enable-linger $USER"
    ]

  defp note(:launchd, _env_file),
    do: ["the agent runs in your login session and uses the agent CLI's own sign-in"]

  defp xml(text),
    do:
      text
      |> String.replace("&", "&amp;")
      |> String.replace("<", "&lt;")
      |> String.replace(">", "&gt;")
end
