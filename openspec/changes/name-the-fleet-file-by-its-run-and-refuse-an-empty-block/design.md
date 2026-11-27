## Context

`fleet_args/3` runs once per `mix host.converge`, before the play, and the
runner reads the file while Ansible runs. The file holds public keys and
addresses only, but a name that two runs share lets one host take another's
rows.

## Decisions

### D1 Random bytes and the pid, created exclusively

`"lagrange-fleet-" <> System.pid() <> "-" <> Base.url_encode64(
:crypto.strong_rand_bytes(12), padding: false) <> ".json"`, opened with
`[:write, :exclusive]` and then `File.chmod!(file, 0o600)`. `:exclusive`
turns a collision into `{:error, :eexist}`, which raises `Mix.Error`. The
pid alone is not enough (pid reuse after a run ends), and random bytes alone
are enough in practice; both cost one line.

Skipped: `Temp`-style libraries and a per-host directory. The stdlib covers
it.

### D2 Delete in an `after`

The play call sits in `try ... after File.rm(file) end`. A raise in the
runner and a non-zero exit both remove the file. A `kill -9` of the VM leaves
one file, as every temp file does.

### D3 The refusal is in `Fleet.vars/3`

`derive/2` already knows `clients/2`. `vars/3` returns the refusal when
`authorized == []` and `clients/2` is not empty, so the check runs for the
right host name, before any file is written, and `host.fleet add`'s own use
of `derive/2` is unchanged. A host with no clients (a head of a chain with no
seat) keeps an empty block, as it does today.

Open question for the person: "a host whose inventory names fleet keys" is
read here as "a host the fleet file gives clients". If it should also cover a
host whose own repository sets keys by hand, say so and the check moves to
the role as an `assert`.

## Risks / Trade-offs

- A fleet row recorded before its `fleet_key` was scanned now stops the
  converge of the hosts it talks to. That is the intended stop: the
  alternative is the lockout of the incident.
