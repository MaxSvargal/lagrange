# SCR-001: the delta modifies a title the living spec does not hold

Status: accepted

Recommended: accept; rename the requirement first and keep the title of S3.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-295`
Iterations affected: 0 (found while archiving the backlog, 2026-12-29)
Cost to date on this criterion: $0.00

## Current text

> ### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole on request, under MODIFIED, with S3 titled "the service proves a tip once and the timer follows the schedule"

## Why the loop cannot satisfy it

The living requirement ends "whole each night" and its S3 is titled "the nightly request proves a covered tip whole". `openspec archive` matches a MODIFIED block by its title, and strict validation refuses one that omits a living scenario title.

## Fault layer

Spec

## Proposed replacement

> A RENAMED block from "whole each night" to "whole on request" before the MODIFIED block, and S3 under its living title.

## Behavior change?

**NO**

Only titles change; the text of the requirement and of S3 stays as approved.

## Blast radius

local
Capabilities affected: deployment

## Decision

By: orchestrator as the person (standing grant 1)
Date: 2026-12-29
Rationale: The archive needs the living titles. `replace-prepush-with-an-async-mix-check` removes the requirement later, and its REMOVED block now names the new title.
