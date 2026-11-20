## REMOVED Requirements

### Requirement: `deployment/FR-006` — the host's capabilities are read from the running kernel, never assumed by the installer

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-006` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-009` — a sandbox reaches the internet, and only through the allowlist

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-009` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-010` — the edge does not start before the gate can answer

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-010` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-011` — the edge's configuration API is reachable only from the host's filesystem

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-011` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-012` — after the cutover, every listener on the host is accounted for

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-012` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-013` — administrative access is by key, and the account that administers is not the account that serves

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-013` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-014` — the inbound surface is default-deny, and the egress path is proven after the firewall exists

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-014` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-015` — hardening MUST NOT disable the facilities confinement is built from

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-015` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-016` — a secret reaches a process without passing through a file anything else can read

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-016` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-017` — memory pressure kills the build or the sandbox, never the platform

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-017` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-018` — security updates install themselves; restarts stay deliberate

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-018` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-019` — the host's logs survive a reboot and cannot fill its disk

**Reason**: It moves to the `host-hardening` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-019` is held by `openspec/specs/host-hardening/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-145` — a deploy takes the product's backup before setup

**Reason**: It moves to the `host-backup` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-145` is held by `openspec/specs/host-backup/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-146` — a rewrite of the release environment keeps the previous file through the overlap

**Reason**: It moves to the `host-backup` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-146` is held by `openspec/specs/host-backup/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-149` — `mix host.escrow_init` sets up a product's escrow keys once

**Reason**: It moves to the `host-backup` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-149` is held by `openspec/specs/host-backup/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-148` — the escrow captures the operator's settings

**Reason**: It moves to the `host-backup` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-148` is held by `openspec/specs/host-backup/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-201` — a restore refuses to generate a backup passphrase

**Reason**: It moves to the `host-backup` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-201` is held by `openspec/specs/host-backup/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-211` — a host that holds backups refuses to generate a new passphrase

**Reason**: It moves to the `host-backup` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-211` is held by `openspec/specs/host-backup/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-212` — a host that has converged refuses to replace a secret its data or logins depend on

**Reason**: It moves to the `host-backup` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-212` is held by `openspec/specs/host-backup/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-255` - a loop checkout's own plugins are installed for its account and the probe names a missing skill

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-255` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-256` - a loop account starts and awaits a prepush run with one command

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-256` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-259` - a loop account runs one prepush per seat

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-259` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-261` - a prepush run can be cancelled

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-261` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-263` - every seat clone of a repository shares one recorded-pass store

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-263` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-305` - a mirror-only repository row makes no checkout

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-305` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-306` - an apt source that does not answer warns and does not stop the converge

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-306` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-349` - run and gate units live in a slice sized by the role

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-349` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-317` - the prepush seat count binds every start

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-317` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-318` - a newer commit supersedes the older proof of its branch

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-318` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-376` - a loop host whose connections do not fit its cluster is refused

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-376` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-377` - the loop database is held to the loop's connections

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-377` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-379` - the loop database's limit never locks out an open session

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-379` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-345` - a loop host serves a row's staging behind basic auth

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-345` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-346` - installing a row's release swaps back on a failed probe

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-346` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-405` - the loop host's apt packages are the platform's, the extensions' and the host's, merged

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-405` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-407` - the loop account's logs directory has one state a converge reaches and keeps

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-407` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-393` - one prepush runs per repository and branch

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-393` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

### Requirement: `deployment/FR-394` - a wait survives a lost caller

**Reason**: It moves to the `loop-host` capability, which holds its subject, with its id, text and scenarios unchanged.

**Migration**: None: `deployment/FR-394` is held by `openspec/specs/loop-host/spec.md` under the same id, so every citation, scenario tag and lock row stays valid.

