## Context

`LagrangeTestKit.Database.open/3` names the server a run uses. Past the two
named cases it calls `docker` for everything about the server: start, port,
idle stop, space, removal. All that happens inside a server is SQL and does
not depend on how the server started.

## Decisions

1. **Docker first, then the installed PostgreSQL.** A gate host has Docker
   and keeps its tmpfs server. The installed one is the way out for a
   machine with no Docker, so nobody sets a switch.
2. **The pinned major version only.** Another major version orders, plans
   and dumps differently. The kit looks on `PATH`, then in the directories
   Homebrew and Debian use for that version.
3. **The same server settings.** The durability settings, the login and
   `max_connections` are the container's. The time zone is set to UTC,
   which the container has and an installed server does not: it takes the
   machine's.
4. **The data does not outlive the server.** Each server has a directory of
   its own under the account's temporary directory, and a file names the
   shared one. The idle watch stops the server and removes its directory.
   Durability is off, so a directory left by a crash is never started again.
5. **One start at a time.** A link that names the starter's process id is
   the lock. A dead holder's link is taken over. Two servers at once would
   cost memory and break nothing.
6. **No pool.** A run that asks for a server of its own starts one and
   removes it at its end. The pool saves container starts on a gate host.

## Risks

- An installed PostgreSQL may lack an extension the image holds, such as
  `vector`. The template build then fails with the extension's name.

## Forward review

### Related changes

Extends the shared server of `testing/FR-019`, the idle stop of `testing/FR-1498` and the full server of
`testing/FR-12196`. No open change touches how the kit finds its server.

### Options

Two-way door: one internal module and one branch in `Database.open/3`. Removing them brings back the Docker-only kit.

### Load and time budget

MEASURED 2026-12-30: the test kit's helper started the server and built the template in 7.6 s on a Mac at load 23.
Later runs clone from the running server.

### Complexity

A constant number of `initdb`, `pg_ctl` and `ps` calls per start. The idle watch runs one `ps` a minute.

### Resource bounds

One shared server per account with 256 MB of shared buffers, and one more per run that asked for its own. The idle
watch stops a server its run could not.

### Recursion and re-entry

A suite that starts a suite finds the shared server. The start lock is released before a template is built, so no
run waits on itself.

### Failure and degraded mode

With no matching binaries the run stops with one line that names the three ways out, and Docker's own error. A
crashed server's directory is not started again.

### Security and tenancy

The server listens on 127.0.0.1 with scram passwords and no Unix socket. Its directory is readable by the account
alone. It holds test data only.

### Public interface

`Database.unavailable/0` changes its text. `DATABASE_URL`, `LAGRANGE_DB_HOST`, `LAGRANGE_TEST_FRESH_SERVER` and
`LAGRANGE_TEST_PG_IDLE_MINUTES` keep their meaning.

### Observability

`failed_tests_without_docker` falls to 0. The server's log lies beside its data.

### Second and third step

A Garage binary found the same way would bring the object store tests off Docker too.
