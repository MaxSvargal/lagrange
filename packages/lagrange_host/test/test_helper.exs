Gatehouse.Tests.Recorder.attach()

timeout =
  if :local_play in ExUnit.configuration()[:include], do: :timer.minutes(5), else: 180_000

missing_host_tools =
  for {tag, tool} <- [
        flock: "flock",
        systemd_tmpfiles: "systemd-tmpfiles",
        cryptsetup: "cryptsetup"
      ],
      is_nil(System.find_executable(tool)),
      do: tag

not_linux = if :os.type() == {:unix, :linux}, do: [], else: [:linux_host]
not_root = if System.cmd("id", ["-u"]) == {"0\n", 0}, do: [], else: [:root]

ExUnit.start(
  exclude: [:integration_docker, :local_play] ++ missing_host_tools ++ not_linux ++ not_root,
  timeout: timeout
)
