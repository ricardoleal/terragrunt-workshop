# 4. Dependencies

**Time:** 20 minutes

## Goal

Make one unit consume another unit's output, understand why that breaks on
a cold start, and fix it with `mock_outputs`.

## Why it matters

Real infrastructure has order. The app needs the database endpoint; the
service needs the VPC ID. In plain Terraform you either put everything in
one root module, or you pass values around by hand.

Terragrunt lets units stay separate and still talk to each other. The catch
— and it catches everyone once — is that *planning* a unit needs outputs
that may not exist yet.

## Do this

### 1. Write the app unit, without mocks

Create `live/dev/app/terragrunt.hcl`:

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/modules/app"
}

dependency "hello" {
  config_path = "../hello"
}

inputs = {
  prefix = dependency.hello.outputs.name
}
```

`config_path` is relative to **this unit**, so `../hello` is
`live/dev/hello`. The `app` module takes a `prefix` and appends one random
word to it.

### 2. Simulate a fresh checkout

Your `hello` units are currently applied. A teammate cloning the repository
would not have that. Let's see what they see:

```bash
cd ../../..      # back to the repository root
make clean       # remove all state and caches
cd live
terragrunt run --all --non-interactive -- plan
```

### 3. Read the failure

The `hello` units plan fine. The `app` unit cannot:

```
* resolving dependency "hello" outputs: .../live/dev/hello/terragrunt.hcl
  is a dependency of .../live/dev/app/terragrunt.hcl but detected no outputs.
  Either the target module has not been applied yet, or the module has no outputs.

  If this dependency is accessed before the outputs are ready (which can happen
  during the planning phase of an unapplied stack), consider using mock_outputs:
  ...
```

This is the single most common Terragrunt error. It is not a bug. Terragrunt
is refusing to plan with an unknown value, which is correct.

### 4. Add mock outputs

Edit `live/dev/app/terragrunt.hcl` and add two attributes to the dependency
block:

```hcl
dependency "hello" {
  config_path = "../hello"

  mock_outputs = {
    name = "mock-hello"
  }

  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}
```

Now run the same command from `live/`:

```bash
terragrunt run --all --non-interactive -- plan
```

All units plan. `app` shows `prefix = "mock-hello"` — a fake value used
only because the real one does not exist yet.

### 5. Add the production app unit

Create `live/prod/app/terragrunt.hcl` with the same content. `config_path`
stays `"../hello"`; it is resolved relative to this file, so it means
`live/prod/hello`.

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/modules/app"
}

dependency "hello" {
  config_path = "../hello"

  mock_outputs = {
    name = "mock-hello"
  }

  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}

inputs = {
  prefix = dependency.hello.outputs.name
}
```

### 6. Deploy everything, in order

From `live/`:

```bash
terragrunt run --all --non-interactive -- apply
```

Watch the order. `hello` is applied before `app`, in both environments,
without you specifying it anywhere.

### 7. Confirm the mock is gone

```bash
terragrunt output --working-dir dev/app
```

```bash
terragrunt render --working-dir dev/app --non-interactive
```

The `prefix` is now the real name from `dev/hello`, not `mock-hello`.
Terragrunt prefers real outputs whenever they exist; mocks are a fallback.

## You should see

The cold-start failure:

```
❯❯ Run Summary  4 units  557ms
   Succeeded    2
   Failed       2
```

The successful plan after adding mocks:

```
❯❯ Run Summary  4 units
   Succeeded    4
```

The apply:

```
❯❯ Run Summary  4 units
   Succeeded    4
```

And different environments stay separate:

```bash
$ terragrunt output --working-dir dev/app -raw name
hello-fresh-anteater-mosquito

$ terragrunt output --working-dir prod/app -raw name
hello-legal-aardvark-buffalo
```

Note that the `app` name starts with the `hello` name from the same
environment. That is the dependency working.

## Understanding the dependency block

**`config_path`** — where the other unit lives, relative to this one.

**`mock_outputs`** — values to use when the real outputs are unavailable.
Keep the shapes identical to the real outputs (same keys, same types),
otherwise a plan can succeed with mocks and fail with the real thing.

**`mock_outputs_allowed_terraform_commands = ["validate", "plan"]`** — the
safety catch. Mocks are used for `validate` and `plan` only. `apply` and
`destroy` must have real outputs, so you can never accidentally build
infrastructure on top of a fake value.

**Why not always allow mocks?** Because a plan full of mocks is not a plan
of your infrastructure. Use them to make CI able to validate and dry-run a
cold stack, not to make errors disappear.

### Two things worth trying

```bash
# What does the dependency graph look like?
cd live && terragrunt dag graph
```

```bash
# What happens if you apply a unit whose dependency was never applied?
cd live/dev/app && terragrunt apply
```

The second command fails — `apply` is not on the allowed-commands list.
That is the guard rail doing its job. Restore state with
`terragrunt run --all --non-interactive -- apply` from `live/`.

## If it breaks

| Symptom                                            | Fix                                                                                                                                        |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| `detected no outputs` even after applying          | You applied a different environment. Check `pwd` and `terragrunt output` in the dependency.                                                |
| `Error: dependency config_path ... does not exist` | Path is relative to the unit. From `dev/app`, `../hello` is right; `../../dev/hello` is not.                                               |
| Apply used `mock-hello` as the real prefix         | `apply` was in `mock_outputs_allowed_terraform_commands`. Remove it.                                                                       |
| Plan works but apply fails asking for inputs       | The dependency output key does not match the module's variable name. Compare with `terragrunt output` in the dependency.                   |
| Names are identical in dev and prod                | Both units share a state file. Check `terragrunt output --working-dir` in each; `root.hcl`'s `get_terragrunt_dir()` must resolve per unit. |

Next: [Orchestration](05-orchestration.md).
