# SCR-004: a second PGDG source makes apt refuse both, and no requirement says to keep the host's own

Status: accepted

Recommended: add one sentence to `deployment/FR-249` and let task 3.7 land it.

## Trigger

Signature: missing requirement
Criterion: `deployment/FR-249` of this change
Iterations affected: 1 (the `loop_host_adopt` Molecule scenario, first run)
Cost to date on this criterion: $0.00

## Current text

`deployment/FR-249` names the loop cluster, its upgrade and the roles. It says nothing about the apt source that PostgreSQL packages come from.

## Why the converge cannot satisfy it

The `databases` role writes `/etc/apt/sources.list.d/pgdg.list` with its own keyring. A host that got PostgreSQL the way the PGDG page describes (`apt.postgresql.org.sh`) already has a source for the same repository with another `Signed-By` path, and apt then refuses to read either: `Conflicting values set for option Signed-By regarding source https://apt.postgresql.org/pub/repos/apt noble-pgdg`. The first converge of such a host stops at the package step. The acceptance host has `18/main` and `17/main` made by hand, so it is such a host unless proven otherwise.

## Fault layer

Spec

The requirement for adopting an existing cluster stops at the cluster and leaves the repository the cluster's packages came from out.

## Proposed replacement

Append to `deployment/FR-249`: "When another apt file already serves `apt.postgresql.org`, the play SHALL write no PGDG key or source of its own, SHALL print a notice naming that file, and SHALL install the pinned packages from it."

## Behavior change?

**YES**

A host with a PGDG source of its own keeps it and no longer receives the platform's key and source.

## Consequence until accepted

Task 3.7 implements the proposal and its test is graded by itself, not by a scenario of the specs. Everything else proceeds.

## Decision

By: person
Date: 2026-11-07
Rationale: as recommended
