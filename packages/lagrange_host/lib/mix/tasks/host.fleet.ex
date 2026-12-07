defmodule Mix.Tasks.Host.Fleet do
  use Boundary, classify_to: LagrangeHost

  @shortdoc "Adds a host to the fleet, switches its git primary, or writes this workstation's seats"
  @moduledoc """
  Adds a host to the fleet file (`deployment/FR-481`).

      mix host.fleet add NAME OWNER@ADDRESS --role loop|check --products A,B --dir PATH [--fleet FILE]

  Scans the host's ed25519 key, adds the row, names the fleet in `PATH/ops/host.exs`, converges
  the host, records its `/etc/lagrange/fleet.key.pub` as `fleet_key`, then converges each host
  sharing a product with it. Without `--fleet`, the fleet is the one the current host
  repository names.

      mix host.fleet primary NAME [--fleet FILE]

  Makes NAME the fleet's git primary (`deployment/FR-2044`). For each product the old primary
  and NAME share, the old primary's mirror pushes every head and tag to NAME's, none forced, as
  its forward; a ref NAME holds that is no fast-forward of the old one stops the switch with the
  fleet unchanged. Then the fleet's `primary` names NAME, a check row NAME becomes a loop row and
  the old primary takes NAME's old role; the old primary converges first, so it refuses its
  clients before NAME takes them, then NAME, then each host sharing a product with either.

      mix host.fleet seats [--fleet FILE]

  Writes `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs`, else `~/.config/lagrange/heavy-seats.exs`,
  naming each check host of the fleet as a seat of each product it holds (`deployment/FR-484`).
  """
  use Mix.Task

  alias LagrangeHost.Fleet

  @switches [role: :string, products: :string, dir: :string, fleet: :string]

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    case OptionParser.parse(argv, strict: @switches) do
      {opts, ["add", name, ssh], []} -> add(name, ssh, opts, deps)
      {opts, ["primary", name], []} -> primary(name, opts, deps)
      {opts, ["seats"], []} -> seats(opts)
      _ -> Mix.raise("usage: " <> usage())
    end
  end

  defp usage,
    do:
      "mix host.fleet add NAME OWNER@ADDRESS --role loop|check --products A,B --dir PATH [--fleet FILE] | mix host.fleet primary NAME [--fleet FILE] | mix host.fleet seats [--fleet FILE]"

  defp add(name, ssh, opts, deps) do
    path = fleet_path(opts)
    dir = Path.expand(opts[:dir] || Mix.raise("host.fleet: --dir is required; " <> usage()))
    host_exs = Path.join(dir, "ops/host.exs")
    fleet = ok(Fleet.read(path))

    if Fleet.host(fleet, name),
      do: Mix.raise("host.fleet: #{path} already holds #{inspect(name)}")

    unless File.regular?(host_exs), do: Mix.raise("host.fleet: no host repository at #{dir}")

    case LagrangeHost.Inventory.resolve(LagrangeHost.load(dir), dir, name) do
      {:ok, _host} ->
        :ok

      {:error, message} ->
        Mix.raise("host.fleet: #{inspect(name)} is no host of #{dir}: #{message}")
    end

    address = ssh |> String.split("@") |> List.last()
    host_key = ok(Keyword.get(deps, :scan, &scan/1).(address))
    step("scanned", "#{address} #{host_key}")

    row = %{
      name: name,
      ssh: ssh,
      role: role(opts[:role]),
      products: String.split(opts[:products] || "", ",", trim: true),
      dir: Path.relative_to(dir, Path.dirname(path), force: true),
      host_key: host_key
    }

    write(path, fleet.hosts ++ [row], fleet)
    fleet = ok(Fleet.read(path))
    step("added", "#{name} to #{path}")

    name_fleet(host_exs, Path.relative_to(path, dir, force: true))
    converge = Keyword.get(deps, :converge, &converge/1)
    converged(converge.(dir), name)

    fleet_key = ok(Keyword.get(deps, :fleet_key, &fleet_key/1).(ssh))

    write(
      path,
      Enum.map(
        fleet.hosts,
        &if(&1.name == name, do: Map.put(&1, :fleet_key, fleet_key), else: &1)
      ),
      fleet
    )

    step("recorded", "#{name}'s fleet key")

    for peer <- Fleet.sharing(fleet, row) do
      case peer[:dir] do
        nil -> step("skipped", "#{peer.name} has no `dir`; converge it in its repository")
        peer_dir -> converged(converge.(Path.expand(peer_dir, Path.dirname(path))), peer.name)
      end
    end

    :ok
  end

  defp primary(name, opts, deps) do
    path = fleet_path(opts)
    fleet = ok(Fleet.read(path))

    new =
      Fleet.host(fleet, name) || Mix.raise("host.fleet: #{path} names no host #{inspect(name)}")

    old = Fleet.primary(fleet)

    if old && old.name == name, do: Mix.raise("host.fleet: #{name} is the git primary already")

    transfer = Keyword.get(deps, :transfer, &transfer/3)

    for product <- (old && old.products) || [], product in new.products do
      case transfer.(old, new, product) do
        :ok ->
          step("fetched", "every ref of #{old.name}'s #{product} on #{name}")

        {:error, why} ->
          Mix.raise(
            "host.fleet: #{name} cannot take every ref of #{old.name}'s #{product}, the fleet is unchanged: #{why}"
          )
      end
    end

    hosts =
      if Fleet.role?(new, :loop),
        do: fleet.hosts,
        else:
          Enum.map(fleet.hosts, fn
            %{name: ^name} = row -> %{row | role: :loop}
            row when row == old -> %{row | role: new.role}
            row -> row
          end)

    write(path, hosts, Map.put(fleet, :primary, name))
    fleet = ok(Fleet.read(path))
    step("declared", "#{name} the git primary in #{path}")

    converge = Keyword.get(deps, :converge, &converge/1)

    switched =
      Enum.reject([old && Fleet.host(fleet, old.name), Fleet.host(fleet, name)], &is_nil/1)

    for row <-
          Enum.uniq_by(switched ++ Enum.flat_map(switched, &Fleet.sharing(fleet, &1)), & &1.name) do
      case row[:dir] do
        nil -> step("skipped", "#{row.name} has no `dir`; converge it in its repository")
        dir -> converged(converge.(Path.expand(dir, Path.dirname(path))), row.name)
      end
    end

    :ok
  end

  defp transfer(old, new, product) do
    root = LagrangeHost.RoleDefaults.fetch!("loop_host", "lagrange_loop_mirror_root")

    command =
      Enum.map_join(
        [
          "git",
          "--git-dir=#{root}/#{product}.git",
          "push",
          "--porcelain",
          "--push-option=lagrange-forward=#{old.name}",
          Fleet.url(new, product),
          "refs/heads/*:refs/heads/*",
          "refs/tags/*:refs/tags/*"
        ],
        " ",
        &("'" <> String.replace(&1, "'", ~S('\'')) <> "'")
      )

    case System.cmd("ssh", [old.ssh, command], stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      {out, status} ->
        refused = out |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "!"))
        {:error, "#{Enum.join(refused, "; ")} (exit #{status})"}
    end
  end

  defp seats(opts) do
    fleet = ok(Fleet.read(fleet_path(opts)))

    base =
      case System.get_env("XDG_CONFIG_HOME") do
        home when home in [nil, ""] -> Path.join(System.user_home!(), ".config")
        home -> home
      end

    file = Path.join(base, "lagrange/heavy-seats.exs")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, Fleet.workstation_seats(fleet))
    step("wrote", file)
  end

  defp fleet_path(opts) do
    case opts[:fleet] do
      nil ->
        root = File.cwd!()

        case LagrangeHost.load(root).fleet do
          nil -> Mix.raise("host.fleet: #{root}/ops/host.exs names no fleet; pass --fleet FILE")
          fleet -> Path.expand(fleet, root)
        end

      file ->
        Path.expand(file)
    end
  end

  defp role(role) when role in ~w(loop check), do: String.to_existing_atom(role)
  defp role(role), do: Mix.raise("host.fleet: --role is loop or check, not #{inspect(role)}")

  defp write(path, hosts, fleet) do
    data = fleet |> Map.delete(:path) |> Map.put(:hosts, hosts)
    text = data |> inspect(limit: :infinity) |> Code.format_string!() |> IO.iodata_to_binary()
    File.write!(path, text <> "\n")
  end

  defp name_fleet(host_exs, fleet) do
    config = LagrangeHost.data!(host_exs)

    unless Map.has_key?(config, :fleet) do
      text =
        String.replace(File.read!(host_exs), "%{", "%{fleet: #{inspect(fleet)}, ", global: false)

      File.write!(host_exs, text)
      step("named", "the fleet in #{host_exs}")
    end
  end

  defp converged(:ok, name), do: step("converged", name)

  defp converged({:error, message}, name),
    do: Mix.raise("host.fleet: converging #{name}: #{message}")

  defp step(what, detail), do: Mix.shell().info("#{String.pad_trailing(what, 10)} #{detail}")

  defp ok({:ok, value}), do: value
  defp ok({:error, message}), do: Mix.raise("host.fleet: #{message}")

  defp scan(address) do
    case System.cmd("ssh-keyscan", ["-t", "ed25519", address], stderr_to_stdout: false) do
      {out, 0} ->
        case Regex.run(~r/^\S+ (ssh-ed25519 \S+)$/m, out) do
          [_, key] -> {:ok, key}
          nil -> {:error, "#{address} offered no ed25519 host key"}
        end

      {_, status} ->
        {:error, "ssh-keyscan #{address} exited #{status}"}
    end
  end

  defp converge(dir) do
    case System.cmd("mix", ["host.converge"], cd: dir, into: IO.stream()) do
      {_, 0} -> :ok
      {_, status} -> {:error, "mix host.converge exited #{status}"}
    end
  end

  defp fleet_key(ssh) do
    case System.cmd("ssh", [ssh, "cat", "/etc/lagrange/fleet.key.pub"]) do
      {out, 0} -> {:ok, out |> String.split() |> Enum.take(2) |> Enum.join(" ")}
      {_, status} -> {:error, "reading #{ssh}'s fleet key exited #{status}"}
    end
  end
end
