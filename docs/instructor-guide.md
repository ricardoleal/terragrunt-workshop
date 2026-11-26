# Instructor guide

The [Cloud Shell tutorial](../cloudshell-tutorial.md) is the source of truth
for all lab steps.

## Outcomes

By the end, attendees should be able to:

- explain how `find_in_parent_folders` and `read_terragrunt_config` reuse
  configuration across units and environments;
- use Terragrunt path and value functions to locate inputs and derive values;
- explain how local state paths isolate units;
- describe a `dependency` block, when mock outputs are used, and how the
  dependency graph determines execution order;
- compare implicit stacks with explicit stack generation and explain why
  generated unit paths affect state ownership.

Part 1 has nine stops and introduces core functions, local state, files and
SOPS + age. Part 2 is the tenth stop and focuses on dependencies. Both parts
use local state and `hashicorp/random`; attendees need no cloud credentials.
Part 3 and the optional stacks extra use Floci; the explicit-stack demo is
plan-only and uses separate state and a distinct project prefix.

## Preparation

- [ ] Run `make bootstrap`, `make check`, `make fmt-check`,
      `make tutorial-check`, and `make validate`.
- [ ] Rehearse the Cloud Shell tutorial once:
      `cloudshell launch-tutorial cloudshell-tutorial.md`.
- [ ] Confirm attendees can download tools and the `hashicorp/random` provider.
- [ ] For Part 3, check Docker and Compose, then run `make floci-start`
      and `make floci-status`. Part 1 and Part 2 do not require Floci.
- [ ] If demonstrating encrypted sample values, rehearse
      `scripts/sops-bootstrap.sh`. Attendees can skip SOPS and
      still complete the core functions and dependency lessons.
- [ ] Keep the tutorial's cleanup instructions handy.

## Suggested pacing

| Segment           | Focus                                                                             |
| ----------------- | --------------------------------------------------------------------------------- |
| Opening           | Compare the baseline; explain units vs Terraform modules; confirm tools.          |
| Part 1, stops 1–2 | Walk up to shared config, then compare dev/prod.                                  |
| Part 1, stops 3–7 | Derive values from paths, shell, commands and data files.                         |
| Part 1, stop 8    | Inspect per-unit state paths.                                                     |
| Part 1, stop 9    | Show encrypted-at-rest secrets; emphasize not printing secrets in real workflows. |
| Part 2, stop 10   | Plan with mocks, apply dependency first, inspect outputs and DAG.                 |
| Part 3            | Deploy dev unit by unit, then aggregate and parallelize prod in Floci.           |
| Extra             | Compare implicit stacks with generated, plan-only explicit stacks.             |
| Wrap-up           | Ask when to split units and what ordering means for safe changes.                 |

Adjust timing to the room. Skip SOPS first if tool installation or provider
downloads run long; do not skip the dependency exercise if Part 2 is a goal.

## Teaching notes

- Let attendees predict output before running a command; then compare against
  the value Terragrunt renders.
- Explain `mock_outputs` narrowly: it substitutes for missing dependency
  outputs during allowed commands such as `plan`; it is not the applied value.
- Use `terragrunt dag graph` after attendees have seen the VPC-before-subnet
  order in the `run --all` output.
- Secret values are intentionally demo-only. In production, avoid exposing
  decrypted values in terminal output, logs, or Terraform outputs.
