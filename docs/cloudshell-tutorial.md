# Terragrunt Workshop, step by step

<walkthrough-tutorial-duration duration="120"></walkthrough-tutorial-duration>

Two hours. You start with duplicated Terraform and finish with four units
that share one configuration file. Everything runs on this machine: the labs
use the `hashicorp/random` provider, and the S3 backend chapter uses a local
emulator, so no cloud account is needed.

You need Terraform basics (a module, a variable, `plan` and `apply`). You do
**not** need to know Terragrunt; this panel teaches it.

Each step ends with a link that opens the matching chapter in the editor. The
panel is the short version; the chapter is the long explanation.

## 1. Install the tools (5 min)

```sh
make bootstrap
export PATH="$HOME/.local/bin:$PATH"
make check
```

`make bootstrap` installs tenv (the version manager), the `terraform` and
`terragrunt` proxies, and the releases that `.terraform-version` and
`.terragrunt-version` pin — all checksums verified. The `export` is for this
terminal only; new terminals read it from your shell rc.

Both commands now run through tenv, so the files decide the version:
`tenv tf detect` and `tenv tg detect` show the pair this directory uses.
Chapter 1 explains why that matters.

Three green `ok` lines means you are ready.

<walkthrough-editor-open-file filePath="docs/01-setup.md">Open chapter 1 — Setup</walkthrough-editor-open-file>

## 2. See the problem (10 min)

`baseline/` is plain Terraform: two root modules, `dev` and `prod`, copied
from each other. Diff them:

```sh
cd "$(git rev-parse --show-toplevel)"
diff -u baseline/dev/main.tf baseline/prod/main.tf
```

Then deploy both, the way a team would have the first time:

```sh
cd "$(git rev-parse --show-toplevel)/baseline/dev"
terraform init
terraform apply -auto-approve
terraform output -raw name
```

```sh
cd "$(git rev-parse --show-toplevel)/baseline/prod"
terraform init
terraform apply -auto-approve
terraform output -raw name
```

Two different names, two copies of the same configuration. The diff is two
lines today. Nobody notices when it becomes five.

<walkthrough-editor-open-file filePath="docs/00-the-problem.md">Open chapter 0 — The problem</walkthrough-editor-open-file>

## 3. Your first unit (17 min)

Terragrunt is a **wrapper**, not a new language. A *unit* is a directory with
a `terragrunt.hcl` file. That file says:

- where the Terraform code is (`terraform.source`)
- what values to pass to it (`inputs`)
- how to configure state and providers (step 4)

Create the directory:

```sh
mkdir -p "$(git rev-parse --show-toplevel)/live/dev/hello"
```

In the editor's file tree, create `live/dev/hello/terragrunt.hcl`:

```hcl
terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
  env  = "dev"
}
```

`get_repo_root()` is the top of this git checkout, so the path works from any
directory. `inputs` are just Terraform variables: `modules/hello` declares
`name` and `env` and creates a `random_pet`.

Run it:

```sh
cd "$(git rev-parse --show-toplevel)/live/dev/hello"
terragrunt init
terragrunt plan
terragrunt apply
terragrunt output
```

Terragrunt copies `modules/hello` into `.terragrunt-cache`, generates a few
files there, and then calls Terraform. `apply` asks for confirmation exactly
like Terraform; type `yes`.

Look at the directory:

```sh
ls -a
```

There is **no state file** next to `terragrunt.hcl`. Without a backend,
Terraform keeps state inside the cache. That is the hook for step 4.

Now add production. Create `live/prod/hello/terragrunt.hcl` — the same file
with one different word:

```sh
mkdir -p "$(git rev-parse --show-toplevel)/live/prod/hello"
```

```hcl
terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
  env  = "prod"
}
```

```sh
cd "$(git rev-parse --show-toplevel)/live/prod/hello"
terragrunt init
terragrunt apply
terragrunt output -raw name
```

Different name, because each unit has its own state.

<walkthrough-editor-open-file filePath="docs/02-first-unit.md">Open chapter 2 — Your first unit</walkthrough-editor-open-file>

## 4. One root file, many units (20 min)

The two unit files repeat the provider versions, the provider block, and the
backend. Every new unit would copy them again.

Create `live/root.hcl`:

```hcl
locals {
  # path_relative_to_include() returns e.g. "dev/hello",
  # so the first path segment is the environment.
  env = element(split("/", path_relative_to_include()), 0)
}

generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite"

  contents = <<EOT
terraform {
  required_version = ">= 1.6"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}
EOT
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite"

  contents = <<EOT
provider "random" {}
EOT
}

remote_state {
  backend = "local"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    path = "${get_terragrunt_dir()}/terraform.tfstate"
  }
}

inputs = {
  env = local.env
}
```

Now replace **both** unit files with this exact content, byte for byte:

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_repo_root()}/modules/hello"
}

inputs = {
  name = "hello"
}
```

`env` is gone from the unit. It is computed in `root.hcl` from the directory:
`path_relative_to_include()` returns `dev/hello` or `prod/hello`, and we take
the first segment.

See the merge before running anything:

```sh
cd "$(git rev-parse --show-toplevel)/live/dev/hello"
terragrunt render
```

`render` prints the final configuration. Look for `env = "dev"`, the absolute
state path, and the generated files. It is the best debugging command in
Terragrunt.

The backend changed, so throw away the step-3 state (the resources are
disposable):

```sh
cd "$(git rev-parse --show-toplevel)"
rm -rf live/dev/hello/.terragrunt-cache live/prod/hello/.terragrunt-cache
```

Apply both:

```sh
cd "$(git rev-parse --show-toplevel)/live/dev/hello"
terragrunt apply -auto-approve
```

```sh
cd "$(git rev-parse --show-toplevel)/live/prod/hello"
terragrunt apply -auto-approve
```

State is now durable and lives next to each unit:

```sh
cd "$(git rev-parse --show-toplevel)"
ls live/dev/hello live/prod/hello
```

Prove there is no duplication left:

```sh
diff live/dev/hello/terragrunt.hcl live/prod/hello/terragrunt.hcl
```

No output: identical files, different environments, different state.

<walkthrough-editor-open-file filePath="docs/03-dry-with-includes.md">Open chapter 3 — DRY with includes</walkthrough-editor-open-file>

## 5. Units that talk to each other (20 min)

`modules/app` takes a `prefix` and appends a random word. It should use
`hello`'s output, from another unit.

Create `live/dev/app/terragrunt.hcl`:

```sh
mkdir -p "$(git rev-parse --show-toplevel)/live/dev/app"
```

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

`config_path` is relative to this unit, so `../hello` is `live/dev/hello`.

Now simulate a teammate's fresh checkout — no state anywhere:

```sh
cd "$(git rev-parse --show-toplevel)"
make clean
cd live
terragrunt run --all --non-interactive -- plan
```

`hello` plans fine. `app` fails:

```
... but detected no outputs.
Either the target module has not been applied yet, or the module has no outputs.
```

That is not a bug. Terragrunt refuses to plan with a value it does not know.
Give it a stand-in for dry runs by adding two attributes to the dependency:

```hcl
dependency "hello" {
  config_path = "../hello"

  mock_outputs = {
    name = "mock-hello"
  }

  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
}
```

Run the same plan again. All four units plan, and `app` uses `mock-hello`.

Create `live/prod/app/terragrunt.hcl` with the same content as the dev file,
including the mocks; `../hello` resolves relative to that file, so it means
`live/prod/hello`.

```sh
mkdir -p "$(git rev-parse --show-toplevel)/live/prod/app"
```

Apply everything:

```sh
cd "$(git rev-parse --show-toplevel)/live"
terragrunt run --all --non-interactive -- apply
```

Watch the order: `hello` before `app`, in both environments, with no order
declared anywhere. Confirm the mock is gone:

```sh
terragrunt output --working-dir dev/app
```

`prefix` is now the real `hello-...` name. Terragrunt uses mocks only when
real outputs do not exist.

<walkthrough-editor-open-file filePath="docs/04-dependencies.md">Open chapter 4 — Dependencies</walkthrough-editor-open-file>

## 6. Run the graph (20 min, optional)

Terragrunt knows the whole repository from the files alone.

```sh
cd "$(git rev-parse --show-toplevel)/live"
terragrunt find
```

`find` lists the four units. Now the graph:

```sh
terragrunt dag graph
```

It prints DOT; pipe it to `dot -Tsvg > /tmp/graph.svg` if you have graphviz.
`app` depends on `hello`, so `hello` runs first.

```sh
terragrunt run --all --non-interactive -- plan
```

Only production:

```sh
terragrunt run --all --non-interactive --filter 'prod/**' -- plan
```

`run --all` is the CI command: one invocation, correct order, one exit code.

<walkthrough-editor-open-file filePath="docs/05-orchestration.md">Open chapter 5 — Orchestration</walkthrough-editor-open-file>

## 7. A real S3 backend, then clean up (15 min, optional)

Everything so far used `backend = "local"`. Production uses S3, and nothing
else in the repository changes. Start the local S3 emulator — no AWS account,
no Docker, no credentials (first run downloads about 80 MB):

```sh
cd "$(git rev-parse --show-toplevel)"
make emulator
make emulator-ls
```

Replace the `remote_state` block in `live/root.hcl` with this one. Only
`endpoints`, the dummy keys, the `skip_*` settings and `use_path_style` are
emulator-specific:

```hcl
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite"
  }

  config = {
    bucket     = "tg-state"
    key        = "${path_relative_to_include()}/terraform.tfstate"
    region     = "us-east-1"
    access_key = "test"
    secret_key = "test"
    endpoints  = { s3 = "http://127.0.0.1:4566" }

    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true

    use_path_style = true
    use_lockfile   = true
  }
}
```

`path_relative_to_include()` gives every unit a unique key, which is why one
`root.hcl` works for all of them. Move the state into the bucket:

```sh
cd "$(git rev-parse --show-toplevel)"
make clean
cd live
terragrunt run --all --non-interactive -- apply
cd ..
make emulator-ls
```

Four objects, one per unit. Now tear down and stop the emulator. (If you
skipped the emulator, these two commands are still how you clean up.)

```sh
cd "$(git rev-parse --show-toplevel)/live"
terragrunt run --all --non-interactive -- destroy
```

```sh
cd "$(git rev-parse --show-toplevel)"
make emulator-down
make clean
```

Destroy runs in reverse: `app` before `hello`. Put `backend = "local"` back
in `live/root.hcl` when you are done with the emulator.

<walkthrough-editor-open-file filePath="docs/06-backends.md">Open chapter 6 — Backends</walkthrough-editor-open-file>

## Wrap-up

<walkthrough-conclusion-trophy></walkthrough-conclusion-trophy>

You built four units, two environments, one `root.hcl`, and one state file per
unit. That is the production pattern: units are cheap, so you can afford one
per service *and* per environment.

If you fall behind, `make solution CH=03` (or `02`, `04`, `05`, `06`) restores
`live/` to the end of that chapter.

<walkthrough-editor-open-file filePath="docs/cheat-sheet.md">Open the cheat sheet</walkthrough-editor-open-file>

<walkthrough-editor-open-file filePath="docs/troubleshooting.md">Open the troubleshooting guide</walkthrough-editor-open-file>
