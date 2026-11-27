# Terragrunt functions, step by step

<walkthrough-tutorial-duration duration="120"></walkthrough-tutorial-duration>

Ten stops through the first two parts of the workshop lab. Each stop is one
small folder with one `terragrunt.hcl`: you apply it, then read what the
functions returned. These parts use local state and `hashicorp/random`.
Part 3 uses the AWS provider with a local emulator; no cloud account is needed.

Stops 1–9 are **part 1**: Terragrunt functions, local state and secrets.
Stop 10 is **part 2**: dependencies, mock outputs and DAG run order.
The final steps are **part 3**: an AWS-shaped scenario in Floci.
An optional extra compares implicit and explicit stacks using those same units.

Run the steps in order. Commands with a `cd` can be pasted from any directory
inside this Git checkout; other commands continue in the previous directory.
Each block ends with `;` to keep pasted blocks separate.

## Part 1 — shared configuration and functions

Set up the tools, compare duplicated Terraform configurations, and use
Terragrunt includes and functions to share settings between dev and prod.
Explore paths, environment values, local state, and encrypted demo secrets.

## 1. Install the tools (5 min)

```sh
cd "$(git rev-parse --show-toplevel)"
make bootstrap
export PATH="$HOME/.local/bin:$PATH"
unset TF_PLUGIN_CACHE_DIR
export TG_PROVIDER_CACHE="${TG_PROVIDER_CACHE:-1}"
make check;
```

Three green `ok` lines means terraform, terragrunt and tenv are ready.
`make bootstrap` installs tenv plus the versions pinned in
`.terraform-version` and `.terragrunt-version`, all checksum-verified.

In Cloud Shell it also adds HCL syntax highlighting to the editor (the
HashiCorp HCL extension, installed by boot). If `.hcl` files still look like
plain text, run `Ctrl+Shift+P` → `Developer: Reload Window`.

The same run installs `delta` (the diff viewer stop 3 uses), sets
`TG_LOG_FORMAT=bare`, and enables Terragrunt's shared provider cache in your
shell rc. The commands above enable the cache in this terminal too. The
Terragrunt cache avoids duplicate provider downloads and supports parallel
runs; `TF_PLUGIN_CACHE_DIR` is unset here because Terraform's cache does not
safely handle concurrent initialization.

## 2. Baseline — duplicated Terraform (5 min)

Open <walkthrough-editor-open-file filePath="baseline/dev/main.tf">baseline/dev/main.tf</walkthrough-editor-open-file>
and <walkthrough-editor-open-file filePath="baseline/prod/main.tf">baseline/prod/main.tf</walkthrough-editor-open-file>.
These are independent, plain Terraform configurations:

```sh
cd "$(git rev-parse --show-toplevel)"
diff -u baseline/dev/main.tf baseline/prod/main.tf;
```

The provider constraint and name length differ; the provider and backend
configuration is duplicated. `diff` returns exit code 1 when files differ,
which is expected here. The next steps reuse shared configuration instead.
No baseline resources need to be created.

## 3. Stop 1 — `find_in_parent_folders` (5 min)

Open <walkthrough-editor-open-file filePath="dev/hello/terragrunt.hcl">dev/hello/terragrunt.hcl</walkthrough-editor-open-file>:

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}
```

Those two lines walk up from the unit folder until they find `root.hcl`.
No `../../..` counting, so the same file works at any depth.

Render the unit to see what the include added:

```sh
cd "$(git rev-parse --show-toplevel)/dev/hello"
terragrunt render;
```

The `generate` blocks in that output specify `backend.tf`, `provider.tf` and
`versions.tf`. They come from
<walkthrough-editor-open-file filePath="root.hcl">root.hcl</walkthrough-editor-open-file>,
not from this unit.

## 4. Stop 2 — `read_terragrunt_config` (4 min)

<walkthrough-editor-open-file filePath="dev/env.hcl">dev/env.hcl</walkthrough-editor-open-file>
holds three values: `env`, `vpc_cidr`, `subnet_cidr`. Any unit
reads it in one line, and the `.locals` at the end picks the block:

```hcl
locals {
  env_cfg = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}
```

Apply the same unit in both environments and compare the resource names:

```sh
cd "$(git rev-parse --show-toplevel)/dev/hello"
terragrunt run --non-interactive -- apply -auto-approve
terragrunt output name;
```

```sh
cd "$(git rev-parse --show-toplevel)/prod/hello"
terragrunt run --non-interactive -- apply -auto-approve
terragrunt output name;
```

You get `"dev-hello-<pet>"` and `"prod-hello-<pet>"` (Terragrunt prints the
value quoted). The `.hcl` files have the same configuration, but different
comments; the `env.hcl` they find also differs. Try changing `env = "dev"`
to `"dev2"` in `dev/env.hcl`, re-apply, and watch the name change — then
change it back.

## 5. Stop 3 — path functions (6 min)

<walkthrough-editor-open-file filePath="tour.hcl">tour.hcl</walkthrough-editor-open-file>
computes one value per function from the guide. The lab is written once:
`dev/tour/terragrunt.hcl` and `prod/tour/terragrunt.hcl` hold nothing but
their `include` blocks. The module behind it has no resources, so `apply` is
instant. Apply the dev unit and save its non-secret values in a private folder:

```sh
umask 077
mkdir -p "$HOME/.cache/terragrunt-workshop/tour"
cd "$(git rev-parse --show-toplevel)/dev/tour"
terragrunt run --non-interactive -- apply -auto-approve
terragrunt output values | sed '/"api_token" =/d; /"db_password" =/d' > "$HOME/.cache/terragrunt-workshop/tour/dev-tour.hcl";
```

Then the prod unit, into a second file:

```sh
cd "$(git rev-parse --show-toplevel)/prod/tour"
terragrunt run --non-interactive -- apply -auto-approve
terragrunt output values | sed '/"api_token" =/d; /"db_password" =/d' > "$HOME/.cache/terragrunt-workshop/tour/prod-tour.hcl";
```

Now diff the two with `delta` (installed by `make bootstrap`), side by side:

```sh
delta --side-by-side --paging=never "$HOME/.cache/terragrunt-workshop/tour/dev-tour.hcl" "$HOME/.cache/terragrunt-workshop/tour/prod-tour.hcl";
```

Two columns, same line numbers on both sides. Long absolute paths wrap inside
their own column, so nothing is cut off — widen the terminal if you want them
on one line each. `delta` returns exit code 1 when files differ, as expected.

`delta` marks every line that differs: the four location values (`here`,
`from_root`, `from_repo`, `unit_env`), the `env_cfg` CIDRs, and the values
built from the env name (`size`, `queue_name`, `slug`, `merged.name`,
`user_data`). `to_root`, `stack` and `repo_root` are identical: the file never
changed.

The two unit files differ only in the comment that names their environment —
all the work is in the shared `tour.hcl`. Compare the code only — `sed`
filters `#` comments, and `<(...)` hands that filtered text to `delta` without
touching the files:

```sh
cd "$(git rev-parse --show-toplevel)"
delta --side-by-side --paging=never <(sed -E 's/(^|[[:space:]])#.*$//' dev/tour/terragrunt.hcl) <(sed -E 's/(^|[[:space:]])#.*$//' prod/tour/terragrunt.hcl);
```

This prints nothing — that is the result. `delta` exits 0 when the two sides
match, 1 when they differ, so a silent run with no error is the proof that both
files hold the same code. `--side-by-side` (`-s`) is delta's two-column layout;
`-w 160` gives it more room when lines are long. The comments stay in the
files: `sed` filtered them for this one comparison only.

| Key         | What it shows                                     |
| ----------- | ------------------------------------------------- |
| `from_root` | `dev/tour` — root folder down to this unit        |
| `to_root`   | `../..` — the way back up                         |
| `repo_root` | top folder of the git repository                  |
| `from_repo` | `dev/tour` inside the repository                 |
| `stack`     | `tour` — `basename()` of the unit folder          |
| `unit_env`  | `dev` — `basename()` of the parent folder         |

## 6. Stop 4 — the text toolbox (3 min)

The same values stop 3 saved. Filter the live output down to the
pure-function results:

```sh
cd "$(git rev-parse --show-toplevel)/dev/tour"
terragrunt output values | grep -E '"(fallback_size|size|queue_name|slug|version)"';
```

- `fallback_size = "small"` — `try()`: `env.hcl` has no `instance_size`
- `size = "small"` in dev, `"large"` in prod — `lookup()` with a default
- `queue_name = "dev-orders-queue"` — `format()`
- `slug = "dev-tour"` — `join("-", split("/", ...))`
- `version = "1.2.3"` — `regex()` against `release-v1.2.3`

For `merge()`, look at the map itself:

```sh
terragrunt output values | grep -A5 '"merged"';
```

Shared defaults plus the unit's overrides: last one wins.

## 7. Stop 5 — `get_env` (3 min)

The lab reads your shell, with a fallback:

```hcl
tour_mode = get_env("TOUR_MODE", "demo")
```

```sh
cd "$(git rev-parse --show-toplevel)/dev/tour"
terragrunt output values | grep tour_mode
TOUR_MODE=workshop terragrunt run --non-interactive -- apply -auto-approve
terragrunt output values | grep tour_mode;
```

First `"demo"`, then `"workshop"` — no file edited. Clear the variable and
re-apply once you have seen it, or `"workshop"` stays in state:

```sh
unset TOUR_MODE
terragrunt run --non-interactive -- apply -auto-approve;
```

## 8. Stops 6–7 — values from the machine and from files (4 min)

Still in `dev/tour`:

```sh
terragrunt output values | grep -E '"(git_sha|os)"';
```

`git_sha` is
`run_cmd("--terragrunt-quiet", "git", "rev-parse", "--short", "HEAD")`, and
`os` is `get_platform()`. Terragrunt can cache `run_cmd` results during a
run; keep commands fast and never print secrets with it. The `--terragrunt-quiet`
first argument keeps the command's own output off stdout; without it that short
SHA would be echoed onto every command that reads this file — including the
stop 3 files you just diffed.

The lab also reads the shared `data/` folder using
`get_parent_terragrunt_dir()`:

```sh
terragrunt output values | grep -A3 '"config"'
terragrunt output values | grep -A4 '"tags"'
terragrunt output values | grep -A2 user_data;
```

`config` is a map from
<walkthrough-editor-open-file filePath="data/config.json">config.json</walkthrough-editor-open-file>,
`tags` from
<walkthrough-editor-open-file filePath="data/tags.yaml">tags.yaml</walkthrough-editor-open-file>,
and `user_data` is
<walkthrough-editor-open-file filePath="data/init.sh.tpl">init.sh.tpl</walkthrough-editor-open-file>
with `${env}` already filled in. Add `"max_connections": 100` to
<walkthrough-editor-open-file filePath="data/config.json">config.json</walkthrough-editor-open-file>,
re-apply, and it appears.

## 9. Stop 8 — one state file per stack (3 min)

<walkthrough-editor-open-file filePath="root.hcl">root.hcl</walkthrough-editor-open-file>
names every state file from the unit's path:

```hcl
config = {
  path = "${get_parent_terragrunt_dir()}/.state/${path_relative_to_include()}.tfstate"
}
```

List what that produced so far:

```sh
cd "$(git rev-parse --show-toplevel)"
find .state -name '*.tfstate' | sort;
```

One file per unit you applied, and no unit ever typed its own path. That is
also why `terragrunt output` in dev never shows prod values.

## 10. Stop 9 — `sops_decrypt_file` with age (8 min)

Open <walkthrough-editor-open-file filePath="data/secrets.enc.yaml">data/secrets.enc.yaml</walkthrough-editor-open-file>:
it is encrypted, so it **can** live in git. The tool is
[age](https://age-encryption.org), which is local: no KMS, no AWS, no
network. Use demo secrets only: this exercise prints them and stores them in
local Terraform state. Bootstrap it once with
<walkthrough-editor-open-file filePath="scripts/sops-bootstrap.sh">scripts/sops-bootstrap.sh</walkthrough-editor-open-file>:

```sh
cd "$(git rev-parse --show-toplevel)"
./scripts/sops-bootstrap.sh;
```

That generates `~/.config/sops/age/keys.txt` if you have no key, encrypts
`data/secrets.yaml` (plaintext, gitignored) into `data/secrets.enc.yaml`,
and decrypts it back once to prove the roundtrip. It replaces the encrypted
sample if it cannot be decrypted with your key. On a fresh Cloud Shell it
also installs `sops` and `age` from pinned, checksum-verified releases (no
apt, no sudo).

Terragrunt needs the key path in its environment, so export it in this shell:

```sh
export SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt"
cd "$(git rev-parse --show-toplevel)/dev/tour"
terragrunt run --non-interactive -- apply -auto-approve
terragrunt output values | grep -E "db_password|api_token";
```

These are demo values. The `try()` around `sops_decrypt_file()` falls back if
the file or key is unavailable. Decrypted values shown here also enter local
Terraform state and may be printed in plans and outputs; never use real secrets
in this demo.

The key stays on your machine. On Cloud Shell it lives in `$HOME`, so it
survives a reconnect — but a new terminal needs the `export` again (or add
that line to `~/.bashrc`).

## Part 2 — dependencies and orchestration

Connect units using dependency outputs, plan with mock values when needed, and
see how Terragrunt orders a multi-unit run. Apply the stack, inspect its graph,
then clean up the resources from the first two parts.

## 11. Part 2 — dependencies, mock outputs and run order (6 min)

<walkthrough-editor-open-file filePath="dev/subnet/terragrunt.hcl">dev/subnet/terragrunt.hcl</walkthrough-editor-open-file>
declares a dependency on `../vpc` and passes its output through:

```hcl
vpc_id = dependency.vpc.outputs.id
```

Plan the whole dev stack and watch `vpc` finish before `subnet` starts:

```sh
cd "$(git rev-parse --show-toplevel)/dev"
terragrunt run --all --non-interactive --filter './hello' --filter './tour' --filter './vpc' --filter './subnet' -- plan;
```

The run summary should say `4 units`. If `vpc` has no state or outputs,
Terragrunt warns that it is using the configured mock `id = "vpc-mock"`.
Mocks are allowed for `plan` and `validate`, not for `apply`. When real
outputs already exist, plan uses them instead.

Apply the stack and read the real output flow:

```sh
cd "$(git rev-parse --show-toplevel)/dev"
terragrunt run --all --non-interactive --filter './hello' --filter './tour' --filter './vpc' --filter './subnet' -- apply -auto-approve
terragrunt output --working-dir vpc -raw id
terragrunt output --working-dir subnet -raw id;
```

The subnet id contains the real VPC id. Print the dependency graph:

```sh
terragrunt dag graph;
```

## 12. Clean up (2 min)

```sh
cd "$(git rev-parse --show-toplevel)/dev"
terragrunt run --all --non-interactive --filter './hello' --filter './tour' --filter './vpc' --filter './subnet' -- destroy -auto-approve
cd ../prod
terragrunt run --all --non-interactive --filter './hello' --filter './tour' -- destroy -auto-approve;
```

Dev had all four units applied in stop 10; prod only ever ran `hello` and
`tour`, so those are the two destroyed there. `dependency` units read the
`vpc` output, which no longer exists once state is gone — that is why the
untouched prod `subnet` cannot be included. Terraform retains state files
after destroy; do not delete them if you need their history. If you also
applied prod `vpc` and `subnet`, destroy those in dependency order too.

## Part 3 — an AWS-shaped environment

Use Floci and the AWS provider to explore VPC, EKS, RDS, S3, and Route 53
configurations without an AWS account. Deploy dev unit by unit, run prod as a
stack, compare the environments, and clean up. An optional extra compares
implicit and explicit stacks. This part requires Docker and downloads provider
binaries.

## 13. Start Floci for part 3 (optional, 5 min)

Start the pinned local AWS emulator. This step requires Docker and the Docker
Compose plugin; Cloud Shell provides Docker. The first run downloads the image:

```sh
cd "$(git rev-parse --show-toplevel)"
make floci-start
make floci-status;
```

`make floci-start` waits until Floci responds on `127.0.0.1:4566`. It is
safe to run again. If it fails, run `make floci-logs` and check that Docker is
running and ports 4566 and 4500 are free. Open the dashboard at
`http://127.0.0.1:4500` locally, or use Cloud Shell Web Preview on port 4500.
Do not use `http://127.0.0.1:4566/_floci/ui`: that launcher requires access to
the Docker socket, which this setup intentionally does not grant. No AWS
credentials are needed to start Floci.
Floci runs detached, so it remains available after this command finishes.
This setup does not mount Docker's socket; services that need to launch
containers, such as Lambda, cannot run their workloads.

Floci stores its data in `~/.local/share/terragrunt-workshop/floci`. Cloud
Shell retains this directory between normal sessions; after the VM is
discarded, run `make floci-start` again. Ephemeral Cloud Shell does not retain
the data.

## 14. Part 3 — set the project (optional, 5 min)

Before deploying either environment, open
<walkthrough-editor-open-file filePath="real-world/project.hcl">real-world/project.hcl</walkthrough-editor-open-file>
and fill in `project` and `dns_name`. The starter values are `tgw` and
`workshop.invalid`; replace them or enter those values for the exercise.
Use 3–12 lowercase letters, digits or hyphens for the project name, starting
and ending with a letter or digit. Keep the DNS name under `.invalid` so it
cannot be confused with real DNS. Both environments inherit these settings.
Changing them after deployment can replace resources; choose them first.
Route 53 creates a zone per environment, such as
`tgw-dev-use1.workshop.invalid`, with an example `app` record pointing to
the reserved documentation address `203.0.113.10`.

## 15. Compare environments (optional, 5 min)

The <walkthrough-editor-open-file filePath="real-world/live/dev/us-east-1/vpc/terragrunt.hcl">VPC unit</walkthrough-editor-open-file>
uses a versioned public Terraform module. Like the other units in
`real-world/live/dev/us-east-1`, it includes shared backend, project tags,
environment and region configuration. The tag maps use deep merge.

Open the
<walkthrough-editor-open-file filePath="real-world/project.hcl">project settings</walkthrough-editor-open-file>,
<walkthrough-editor-open-file filePath="real-world/live/dev/us-east-1/region.hcl">region settings</walkthrough-editor-open-file>
and <walkthrough-editor-open-file filePath="real-world/live/dev/environment.hcl">environment settings</walkthrough-editor-open-file>.
With the starter project, they form `tgw-dev-use1`: project `tgw`, environment `dev`, and
short region `use1` (`us-east-1`). Units append their resource purpose.
The <walkthrough-editor-open-file filePath="real-world/live/prod/environment.hcl">prod settings</walkthrough-editor-open-file>
change the environment name and VPC CIDR. The unit files are identical:

```sh
cd "$(git rev-parse --show-toplevel)"
diff -u real-world/live/dev/us-east-1/vpc/terragrunt.hcl real-world/live/prod/us-east-1/vpc/terragrunt.hcl
diff -u real-world/live/dev/environment.hcl real-world/live/prod/environment.hcl;
```

The first diff is empty. The second shows `dev`/`prod` and non-overlapping
CIDRs; its exit code 1 means differences were found. Render each VPC to see
the includes produce (with the starter project) `tgw-dev-use1-vpc` with `10.42.0.0/16` and
`tgw-prod-use1-vpc` with `10.43.0.0/16`:

```sh
cd "$(git rev-parse --show-toplevel)/real-world/live/dev/us-east-1"
terragrunt render --working-dir vpc
cd "$(git rev-parse --show-toplevel)/real-world/live/prod/us-east-1"
terragrunt render --working-dir vpc;
```

## 16. Deploy dev one unit at a time (optional, 10 min)

EKS and RDS depend on the VPC; S3 and Route 53 are independent. Deploy
each unit separately to see the manual ordering. Start with the VPC:

```sh
cd "$(git rev-parse --show-toplevel)/real-world/live/dev/us-east-1"
terragrunt dag graph
terragrunt run --working-dir vpc --non-interactive -- plan && terragrunt run --working-dir vpc --non-interactive -- apply -auto-approve;
```

Next, plan and apply EKS and RDS separately. Their dependencies now read the
real VPC outputs; mocks are only allowed for `plan` and `validate`, never
`apply`.

```sh
terragrunt run --working-dir eks --non-interactive -- plan && terragrunt run --working-dir eks --non-interactive -- apply -auto-approve;
```

```sh
terragrunt run --working-dir rds --non-interactive -- plan && terragrunt run --working-dir rds --non-interactive -- apply -auto-approve;
```

Finally deploy the independent S3 and Route 53 units. Open the
<walkthrough-editor-open-file filePath="real-world/live/dev/us-east-1/s3/terragrunt.hcl">S3 unit</walkthrough-editor-open-file>
to see its configuration:

```sh
terragrunt run --working-dir s3 --non-interactive -- plan && terragrunt run --working-dir s3 --non-interactive -- apply -auto-approve;
```

```sh
terragrunt run --working-dir route53 --non-interactive -- plan && terragrunt run --working-dir route53 --non-interactive -- apply -auto-approve;
```

Inspect the resources in the dashboard, including the S3 bucket in Storage.
With the starter project its name is `tgw-dev-use1-assets`. The provider uses
dummy credentials and local endpoints; Terraform
state remains under `.state/real-world/`.
This is an API-level exercise, not a running production system: EKS has no
working Kubernetes control plane, RDS has no database process, and the
`.invalid` zones and example IP address are not public DNS or a live service.
Floci can report resources as active or available without running workloads.
Never use these settings or the demo database password for real AWS.

## 17. Apply prod and compare (optional, 10 min)

Now aggregate prod's five units in one run instead of issuing commands for
each unit. Terragrunt follows the dependency graph and can run up to two
independent units concurrently:

```sh
cd "$(git rev-parse --show-toplevel)/real-world/live/prod/us-east-1"
terragrunt run --all --parallelism 2 --non-interactive -- plan && terragrunt run --all --parallelism 2 --non-interactive -- apply -auto-approve;
```

Plan uses mock VPC outputs if prod has no state yet. Apply creates the VPC
first and passes its real outputs to EKS and RDS. Aggregation reduces manual
commands; parallel execution can shorten the run, depending on the units.

In the dashboard compare the dev and prod buckets and VPCs. With the starter
project, the buckets are `tgw-dev-use1-assets` and `tgw-prod-use1-assets`.
Each environment has its own names, tags, CIDRs and state; neither deploys
anything to real AWS.

Read the VPC outputs that the other units consume:

```sh
cd "$(git rev-parse --show-toplevel)/real-world/live/dev/us-east-1"
terragrunt output --working-dir vpc -raw vpc_id
terragrunt output --working-dir vpc -json public_subnets
cd "$(git rev-parse --show-toplevel)/real-world/live/prod/us-east-1"
terragrunt output --working-dir vpc -raw vpc_id
terragrunt output --working-dir vpc -json public_subnets;
```

## 18. Clean up part 3 (optional, 10 min)

Destroy prod in dependency order. Skip this command if you did not apply
prod:

```sh
cd "$(git rev-parse --show-toplevel)/real-world/live/prod/us-east-1" && terragrunt run --all --parallelism 1 --non-interactive -- destroy -auto-approve;
```

Once prod cleanup succeeds, destroy dev and stop both Floci and the dashboard.
Stopping containers does not remove Floci's persisted data:

```sh
cd "$(git rev-parse --show-toplevel)/real-world/live/dev/us-east-1" && terragrunt run --all --parallelism 1 --non-interactive -- destroy -auto-approve && cd "$(git rev-parse --show-toplevel)" && make floci-stop;
```

If you put objects in the S3 bucket, remove them before destroying it. If
cleanup fails, leave Floci running, inspect the error, and retry. Do not
delete local state as a workaround; it tracks the resources to remove.

## 19. Extra — implicit stacks (optional, 3 min)

The directories from part 3 already form **implicit stacks**: Terragrunt
discovers their units and builds a dependency graph. Each environment is a
separate stack: in step 16 you ran its units individually; in step 17 you
ran the whole prod stack together.

```sh
cd "$(git rev-parse --show-toplevel)/real-world/live/dev/us-east-1"
terragrunt dag graph
cd "$(git rev-parse --show-toplevel)/real-world/live/prod/us-east-1"
terragrunt dag graph;
```

In both graphs EKS and RDS depend on VPC; S3 and Route 53 are independent.
The arrows point from a dependent to its dependency. Compare the unit
configurations and environment settings again if needed.

## 20. Extra — generate explicit stacks (optional, 5 min)

An **explicit stack** uses `terragrunt.stack.hcl` as a blueprint for generated
units. Open the
<walkthrough-editor-open-file filePath="real-world/stack-example.hcl">example blueprint</walkthrough-editor-open-file>.
It selects the existing live units using the environment and region settings
and preserves their dependency blocks.

Create isolated demo directories outside `real-world/live`, copying the
environment and region settings from each environment. A separate
<walkthrough-editor-open-file filePath="real-world/stack-project.hcl">stack project</walkthrough-editor-open-file>
derives a different project name from the live project and shares its DNS
suffix. For the starter project `tgw`, it is `stk-tgw`.

```sh
cd "$(git rev-parse --show-toplevel)"
(set -e; mkdir real-world/stack-demo; cp real-world/stack-project.hcl real-world/stack-demo/project.hcl; for env in dev prod; do mkdir -p "real-world/stack-demo/$env/us-east-1"; cp "real-world/live/$env/environment.hcl" "real-world/stack-demo/$env/environment.hcl"; cp "real-world/live/$env/us-east-1/region.hcl" "real-world/stack-demo/$env/us-east-1/region.hcl"; cp real-world/stack-example.hcl "real-world/stack-demo/$env/us-east-1/terragrunt.stack.hcl"; done);
```

`mkdir` fails if the demo directory already exists; do not overwrite an
unfinished exercise. Generate the dev and prod stacks:

```sh
cd "$(git rev-parse --show-toplevel)" && terragrunt stack generate --working-dir real-world/stack-demo/dev/us-east-1 && terragrunt stack generate --working-dir real-world/stack-demo/prod/us-east-1;
```

Each `.terragrunt-stack` directory contains the same five units. Start Floci
again if step 18 stopped it, and plan dev:

```sh
make floci-start && cd "$(git rev-parse --show-toplevel)/real-world/stack-demo/dev/us-east-1" && terragrunt stack run --non-interactive --parallelism 1 -- plan;
```

The plan uses mocks for EKS and RDS when the generated VPC has no outputs.
`stack run` regenerates the units before running, so edit the blueprint or
source units, not the generated files. Plan prod separately and compare its
names and CIDR:

```sh
cd "$(git rev-parse --show-toplevel)/real-world/stack-demo/prod/us-east-1" && terragrunt stack run --non-interactive --parallelism 1 -- plan;
```

**Plan only.** The generated units have separate state paths under
`.state/real-world/stack-demo/` and a distinct project prefix from the live
units. The prefix is not globally unique across separate workshop copies.
Do not apply or import this example. Generated stacks are also discovered by
broader `run --all` commands, so clean them up before running commands across
the repository.

## 21. Extra — clean generated stacks (optional, 2 min)

`stack clean` removes generated files, not resources or state. This is safe
here because the example was plan-only. Do not delete state as a substitute
for destroying applied resources.

```sh
cd "$(git rev-parse --show-toplevel)"
(set -e; for env in dev prod; do terragrunt stack clean --working-dir "real-world/stack-demo/$env/us-east-1" --non-interactive; rm "real-world/stack-demo/$env/us-east-1/terragrunt.stack.hcl" "real-world/stack-demo/$env/us-east-1/region.hcl" "real-world/stack-demo/$env/environment.hcl"; rmdir "real-world/stack-demo/$env/us-east-1" "real-world/stack-demo/$env"; done; rm real-world/stack-demo/project.hcl; rmdir real-world/stack-demo; make floci-stop);
```

If a plan or cleanup fails, inspect the error and finish cleanup before
continuing. If you applied anything despite the warning, destroy it using
its own generated stack and state before cleaning the generated files.

This tutorial is the workshop. The README contains setup and reference links.

<walkthrough-editor-open-file filePath="README.md">Open the workshop README</walkthrough-editor-open-file>
