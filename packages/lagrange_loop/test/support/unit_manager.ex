defmodule Lagrange.Loop.UnitManager do
  @moduledoc false
  @run "ExecStart={ path=mix ; argv[]=mix lagrange.loop run ; }"
  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp quoted(path), do: "'" <> String.replace(path, "'", "'\\''") <> "'"

  # The command after `--` of each unit started through `bin`, first first.
  def commands(bin) do
    case File.read(Path.join(bin, "calls")) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            do: line |> String.split(" -- ") |> List.last()

      _ ->
        []
    end
  end

  # A `systemd-run` loop body that writes the unit's variables to `file` as the real
  # one sets them: a bare name takes the caller's value, or empty when it has none.
  def setenv_sh(file) do
    """
    if [ "$1" = --setenv ]; then
      case "$2" in *=*) echo "$2" ;; *) eval "echo \\"$2=\\$$2\\"" ;; esac >> #{quoted(file)}
    fi
    """
  end

  # A user manager that lists each file of `units/` as an active unit (twice when
  # `twice/` holds its name) and shows its `Slice` and `ExecStart` from the file.
  def manager!(dir, units, memory \\ "infinity") do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))
    File.mkdir_p!(Path.join(bin, "twice"))

    for {unit, slice, exec} <- units,
        do: File.write!(Path.join([bin, "units", unit]), "Slice=#{slice}\n#{exec}\n")

    sh = quoted(bin)

    script!(bin, "systemd-run", """
    printf '%s\\n' "$*" >> #{sh}/calls
    while [ "$1" != "--" ]; do
      case "$1" in --unit) unit=$2; shift ;; --slice) slice=$2; shift ;; esac
      shift
    done
    printf 'Slice=%s\\n#{@run}\\n' "$slice" > #{sh}/units/"$unit".service
    """)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *MemoryMax*) echo #{memory} ;;
      *list-units*)
        for f in #{sh}/units/*; do
          [ -f "$f" ] || continue
          n=$(basename "$f")
          echo "$n loaded active running unit"
          if [ -f #{sh}/twice/"$n" ]; then echo "$n loaded active running unit"; fi
        done ;;
      *ExecStart*)
        for u; do
          f=#{sh}/units/"$u"
          case "$u" in *.service|*.scope) [ -f "$f" ] && { echo "Id=$u"; cat "$f"; echo; } ;; esac
        done ;;
      *ActiveState*)
        for u; do :; done
        if [ -f #{sh}/units/"$u".service ]; then echo active; else echo inactive; fi ;;
    esac
    """)

    bin
  end
end
