# SCR-001: the example modules of FR-1258 read as references

Status: accepted
Recommended: accept

## Trigger

The archive promotes `testing/FR-1258` to the testing spec, and the spec refs check then fails on names of modules that exist nowhere.

## Current text

S1: GIVEN facades: [Shop.Resource], from: "Lagrange", a route {"Lagrange.Resource", Shop.Resource} and a lib/ module Shop.Web.Page that calls Lagrange.Resource.get/1; THEN it fails naming Shop.Web.Page, its file and line, the call and Shop.Resource.
S2: WHEN Shop.Resource.Post, an exempt: module and a test module each call Lagrange.Resource.get/1.

## Why the loop cannot satisfy it

The names are examples of a product. The check resolves each name in backticks against the tree, and no such module can be in it.

## Fault layer

Spec text.

## Proposed replacement

S1 names "one facade module of a product", "a page module under lib/" and "the facade"; S2 names "a submodule of the facade".

## Behavior change?

No. The rule, its settings and its tests stay as they are.

## Blast radius

contained

## Downstream regeneration required

None: the scenario ids and the rows of the contract do not change.

## Alternatives considered

A row in the spec refs baseline: refused, it would keep a debt where plain words serve.

## Decision

By: orchestrator (standing grant, item 1)
Date: 2026-12-29
Rationale: the text is corrected without a change of behaviour.
