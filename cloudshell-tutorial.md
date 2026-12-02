# Terragrunt workshop: From Copied Directories to Clean Terragrunt

<walkthrough-tutorial-duration duration="120"></walkthrough-tutorial-duration>

Learn how Terragrunt shares configuration and coordinates infrastructure
across environments.

**Workshop overview**

- **Part 0:** Prepare the tools and shared provider cache.
- **Part 1, stops 1–9:** Explore functions, local state, and demo secrets.
- **Part 2, stop 10:** Connect units with dependencies and mock outputs.
- **Part 3:** Deploy an AWS-shaped environment using the Floci emulator.
- **Extra:** Compare implicit and explicit stacks.

**Part 0** prepares the core workshop in **Parts 1 and 2**. 
**Parts 1 and 2** use local state and `hashicorp/random`; 
**Part 3** uses the AWS provider with a local emulator. No AWS account is required. Part 3 needs Docker and Docker Compose.

**Before you begin:** Open the repository root as the Cloud Shell Editor
workspace so tutorial file links resolve. Run the steps in order and stop if a
command fails, unless an expected exit code is explained. After setup,
commands with `cd` work from any directory inside the checkout; other commands
use the current directory.

Workshop applies are interactive: review the changes and enter `yes` to
approve or `no` to cancel. **Warning:** Cleanup commands destroy resources
automatically, without confirmation.

## Navigate Cloud Shell

The icons below are visual references. Use the matching controls in Cloud
Shell; the icons in this tutorial are not buttons.

- <walkthrough-cloud-shell-icon></walkthrough-cloud-shell-icon> **Cloud Shell:**
  open the terminal from the Google Cloud console and run the workshop commands.
  In the editor, <walkthrough-editor-spotlight spotlightId="menu-terminal">highlight the Terminal menu</walkthrough-editor-spotlight>.
- <walkthrough-cloud-shell-editor-icon></walkthrough-cloud-shell-editor-icon>
  **Editor:** open the repository files. Tutorial file links open them in the
  editor. <walkthrough-editor-spotlight spotlightId="file-explorer">Highlight the file explorer</walkthrough-editor-spotlight>.
- <walkthrough-web-preview-icon></walkthrough-web-preview-icon> **Web Preview:**
  open a service running in Cloud Shell. Part 3 uses port `4500` for its dashboard.

Use the tutorial's **Back** and **Continue/Forward** buttons to move between
steps. Use a command block's copy button to place its commands in the terminal.

## Part 0 — bootstrap

**Problem:** Missing or mismatched tools can block the exercises, and repeated
provider downloads consume limited disk space.

**Approach:** Prepare the workshop environment before working with any units:

- Install the pinned Terraform and Terragrunt versions, plus workshop tools.
- Enable the shared provider cache to reduce duplicate downloads.
- Verify the tools are available. This setup does not create resources.

## 1. Install the tools (5 min)

Run these commands in Bash, the default Cloud Shell terminal.

```sh
cd "$(git rev-parse --show-toplevel)"
make bootstrap
export PATH="$HOME/.local/bin:$PATH"
unset TF_PLUGIN_CACHE_DIR
unset TG_NON_INTERACTIVE TG_WORKING_DIR TF_INPUT TF_CLI_ARGS TF_CLI_ARGS_apply TF_CLI_ARGS_destroy
export TG_PROVIDER_CACHE="${TG_PROVIDER_CACHE:-1}"
make check
source ~/.bashrc
```

The final command reloads `.bashrc` to activate the workshop settings and
`tgw-root` in this terminal. It also re-runs your other shell settings and may
change your prompt.

Reapply the workshop settings in case your shell configuration changed them:

```sh
export PATH="$HOME/.local/bin:$PATH"
unset TF_PLUGIN_CACHE_DIR
unset TG_NON_INTERACTIVE TG_WORKING_DIR TF_INPUT TF_CLI_ARGS TF_CLI_ARGS_apply TF_CLI_ARGS_destroy
export TG_PROVIDER_CACHE="${TG_PROVIDER_CACHE:-1}"
```

Three green `ok` lines means `terraform`, `terragrunt` and `tenv` are ready.
`make bootstrap` installs `tenv` plus the versions pinned in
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

`make bootstrap` adds the `tgw-root` alias to the Bash and Zsh startup files it
updates. New interactive terminals that read those files can use it. If you
did not reload an updated startup file, define it in this terminal:

```sh
alias tgw-root='git rev-parse --show-toplevel'
```

From anywhere inside a Git checkout, `tgw-root` prints its root. For example,
`cd "$(tgw-root)/dev/hello"` moves into the dev `hello` unit. The first
bootstrap command uses the full Git command because the alias is not active
yet. Subsequent commands use the alias.

Check that the alias prints the repository root before continuing:

```sh
tgw-root
```

## Part 1 — shared configuration and functions

**Problem:** Separate `dev` and `prod` Terraform configurations duplicate settings,
making changes harder to maintain consistently.

![Dev and prod duplicate backend and provider configuration while their provider constraints and name lengths differ.](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/part1_baseline_duplicated_terraform.svg)

**Approach:** Start with that duplication, then explore how Terragrunt shares
settings while keeping environment-specific values separate. You will:

- Use includes and functions to find shared and environment-specific settings.
- Compare paths and values, including environment variables and file contents.
- Inspect local state and decrypt demo secrets with SOPS and age.

These units use local state and the `random` provider; no cloud account is
needed.

## 2. Baseline — duplicated Terraform (5 min)

Open <walkthrough-editor-open-file filePath="baseline/dev/main.tf">baseline/dev/main.tf</walkthrough-editor-open-file>
and <walkthrough-editor-open-file filePath="baseline/prod/main.tf">baseline/prod/main.tf</walkthrough-editor-open-file>.
These are independent, plain Terraform configurations:

```sh
cd "$(tgw-root)"
```

Compare the dev and prod Terraform configurations side by side.

```sh
delta --side-by-side --paging=never baseline/dev/main.tf baseline/prod/main.tf
```

The provider constraint and name length differ; the provider and backend
configuration is duplicated. `delta` returns exit code `1` when files differ,
which is expected here. The next steps reuse shared configuration instead.
No baseline resources need to be created.

## 3. Stop 1 — `find_in_parent_folders` (5 min)

Open <walkthrough-editor-select-regex filePath="dev/hello/terragrunt.hcl" regex="^include[^\n]*\n[^\n]*\n\}">dev/hello/terragrunt.hcl</walkthrough-editor-select-regex>:

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}
```

Those two lines walk up from the unit folder until they find `root.hcl`.
No `../../..` counting, so the same file works at any depth.

![find_in_parent_folders walks up from dev/hello to root.hcl](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/stop1_find_in_parent_folders.svg)

Render the unit to see what the include added:

```sh
cd "$(tgw-root)/dev/hello"
terragrunt render
```

The `generate` blocks in that output specify `backend.tf`, `provider.tf` and
`versions.tf`. They come from
<walkthrough-editor-open-file filePath="root.hcl">root.hcl</walkthrough-editor-open-file>,
not from this unit.

## 4. Stop 2 — `read_terragrunt_config` (4 min)

<walkthrough-editor-open-file filePath="dev/env.hcl">dev/env.hcl</walkthrough-editor-open-file>
holds three values: `env`, `vpc_cidr`, `subnet_cidr`.
<walkthrough-editor-select-regex filePath="dev/hello/terragrunt.hcl" regex="locals\s*\{\s*env_cfg\s*=\s*read_terragrunt_config[^\n]*\n\}">dev/hello/terragrunt.hcl</walkthrough-editor-select-regex>
reads it in one line, and the `.locals` at the end picks the block:

```hcl
locals {
  env_cfg = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}
```

![root.hcl and env.hcl combine into the rendered unit config](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/stop2_3_unit_assembly.svg)

Apply the same unit in both environments and compare the resource names:

```sh
cd "$(tgw-root)/dev/hello"
terragrunt apply
```

Read the `name` output from `dev`'s state; the environment prefix is `dev`.

```sh
terragrunt output name
```

Switch to `prod`'s `hello` unit and apply it. Terragrunt reads `prod`'s `env.hcl`
and uses a separate state file. Review the plan and confirm the apply.

```sh
cd "$(tgw-root)/prod/hello"
terragrunt apply
```

Read `prod`'s `name` output and compare its `prod` prefix with `dev`'s.

```sh
terragrunt output name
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
instant. **Prepare the comparison:** create a private folder for non-secret
values:

```sh
umask 077
mkdir -p "$HOME/.cache/terragrunt-workshop/tour"
```

**Dev:** apply the tour and approve the proposed changes. After it succeeds, save
its outputs for comparison, excluding the two named demo-secret fields.

```sh
cd "$(tgw-root)/dev/tour" && terragrunt apply
terragrunt output values | sed '/"api_token" =/d; /"db_password" =/d' > "$HOME/.cache/terragrunt-workshop/tour/dev-tour.hcl"
```

**Prod:** apply the tour for the second file:

```sh
cd "$(tgw-root)/prod/tour"
terragrunt apply
```

Save prod's outputs in a separate file, again excluding the two named
demo-secret fields.

```sh
terragrunt output values | sed '/"api_token" =/d; /"db_password" =/d' > "$HOME/.cache/terragrunt-workshop/tour/prod-tour.hcl"
```

**Compare outputs:** use `delta` (installed by `make bootstrap`) side by side:

```sh
delta --side-by-side --paging=never "$HOME/.cache/terragrunt-workshop/tour/dev-tour.hcl" "$HOME/.cache/terragrunt-workshop/tour/prod-tour.hcl"
```

Two columns show the same line numbers on both sides. `delta` returns exit
code `1` when files differ, as expected.

**Tip:** Widen the terminal to keep long paths on one line in each column.

`delta` marks every line that differs: the four location values (`here`,
`from_root`, `from_repo`, `unit_env`), the `env_cfg` CIDRs, and the values
built from the env name (`size`, `queue_name`, `slug`, `merged.name`,
`user_data`). `to_root`, `stack` and `repo_root` are identical: the file never
changed.

**Compare unit code:** the two unit files differ only in the comment that names their environment —
all the work is in the shared `tour.hcl`. Compare the code only: filter `#`
comments into the private output directory without changing the source files.

```sh
cd "$(tgw-root)" && scripts/strip-comments.sh dev/tour/terragrunt.hcl > "$HOME/.cache/terragrunt-workshop/tour/dev-code.hcl"
scripts/strip-comments.sh prod/tour/terragrunt.hcl > "$HOME/.cache/terragrunt-workshop/tour/prod-code.hcl"
```

Compare the filtered unit files side by side; identical code produces no diff.

```sh
delta --side-by-side --paging=never "$HOME/.cache/terragrunt-workshop/tour/dev-code.hcl" "$HOME/.cache/terragrunt-workshop/tour/prod-code.hcl"
```

This prints nothing — that is the result. `delta` exits `0` when the two sides
match, `1` when they differ, so a silent run with no error is the proof that both
files hold the same code. `--side-by-side` (`-s`) is delta's two-column layout;
`-w 160` gives it more room when lines are long. The comments stay in the
files: `sed` filtered them for this one comparison only.

| Key         | What it shows                              |
| ----------- | ------------------------------------------ |
| `from_root` | `dev/tour` — root folder down to this unit |
| `to_root`   | `../..` — the way back up                  |
| `repo_root` | top folder of the git repository           |
| `from_repo` | `dev/tour` inside the repository           |
| `stack`     | `tour` — `basename()` of the unit folder   |
| `unit_env`  | `dev` — `basename()` of the parent folder  |

## 6. Stop 4 — the text toolbox (3 min)

The same values stop 3 saved. Filter the live output down to the
pure-function results:

```sh
cd "$(tgw-root)/dev/tour" && terragrunt output values | grep -E '"(fallback_size|size|queue_name|slug|version)"'
```

- `fallback_size = "small"` — `try()`: `env.hcl` has no `instance_size`
- `size = "small"` in `dev`, `"large"` in `prod` — `lookup()` with a default
- `queue_name = "dev-orders-queue"` — `format()`
- `slug = "dev-tour"` — `join("-", split("/", ...))`
- `version = "1.2.3"` — `regex()` against `release-v1.2.3`

For `merge()`, look at the map itself:

```sh
terragrunt output values | grep -A5 '"merged"'
```

Shared defaults plus the unit's overrides: last one wins.

## 7. Stop 5 — `get_env` (3 min)

The lab reads your shell, with a fallback in
<walkthrough-editor-select-regex filePath="tour.hcl" regex="^[ \t]*tour_mode[ \t]*=[ \t]*get_env\([^\n]*\)">tour.hcl</walkthrough-editor-select-regex>:

```hcl
tour_mode = get_env("TOUR_MODE", "demo")
```

Read the value currently stored for the `dev` tour. If the variable was unset
when it was last applied, the value is `demo`.

```sh
cd "$(tgw-root)/dev/tour"
terragrunt output values | grep tour_mode
```

Set `TOUR_MODE` for this shell, apply the change interactively, and inspect
the updated output after the apply succeeds.

```sh
export TOUR_MODE=workshop
terragrunt apply
terragrunt output values | grep tour_mode
```

After the second apply, the filtered output includes:

```terminal
  "tour_mode" = "workshop"
```

The value changed from `"demo"` (if the variable was initially unset) to
`"workshop"` — no file edited. Clear the variable and
re-apply once you have seen it, or `"workshop"` stays in state:

```sh
unset TOUR_MODE
terragrunt apply
```

## 8. Stops 6–7 — values from the machine and from files (4 min)

Still in `dev/tour`:

```sh
terragrunt output values | grep -E '"(git_sha|os)"'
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

Show the `config` map and three lines following its heading.

```sh
terragrunt output values | grep -A3 '"config"'
```

Show the `tags` map and four lines following its heading.

```sh
terragrunt output values | grep -A4 '"tags"'
```

Show the rendered `user_data` and two lines of context.

```sh
terragrunt output values | grep -A2 user_data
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

<walkthrough-editor-select-regex filePath="root.hcl" regex="^[ \t]*config[ \t]*=[ \t]*\{\n[^\n]*\n[ \t]*\}">root.hcl</walkthrough-editor-select-regex>
names every state file from the unit's path:

```hcl
config = {
  path = "${get_parent_terragrunt_dir()}/.state/${path_relative_to_include()}.tfstate"
}
```

![Each unit path maps to its own tfstate file](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/stop8_state_per_unit.svg)

List what that produced so far:

```sh
cd "$(tgw-root)"
find .state -name '*.tfstate' | sort
```

One file per unit you applied, and no unit ever typed its own path. That is
also why `terragrunt output` in `dev` never shows `prod` values.

## 10. Stop 9 — `sops_decrypt_file` with age (8 min)

Open <walkthrough-editor-open-file filePath="data/secrets.enc.yaml">data/secrets.enc.yaml</walkthrough-editor-open-file>:
it is encrypted, so it **can** live in git. The tool is
[age](https://age-encryption.org), which is local: no KMS, no AWS, no
network. Use demo secrets only: this exercise prints them and stores them in
local Terraform state. Bootstrap it once with
<walkthrough-editor-open-file filePath="scripts/sops-bootstrap.sh">scripts/sops-bootstrap.sh</walkthrough-editor-open-file>:

![SOPS and age encrypt and decrypt flow](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/stop9_sops_age_flow.svg)

```sh
cd "$(tgw-root)"
./scripts/sops-bootstrap.sh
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
```

Apply the `dev` tour with the `age` key available. After a successful apply,
display the two decrypted demo values. These values also enter local state.

```sh
cd "$(tgw-root)/dev/tour"
terragrunt apply
terragrunt output values | grep -E "db_password|api_token"
```

These are demo values. The `try()` around `sops_decrypt_file()` falls back if
the file or key is unavailable. Decrypted values shown here also enter local
Terraform state and may be printed in plans and outputs; never use real secrets
in this demo.

The key stays on your machine. On Cloud Shell it lives in `$HOME`, so it
survives a reconnect — but a new terminal needs the `export` again (or add
that line to `~/.bashrc`).

## Part 2 — dependencies and orchestration

**Problem:** A subnet needs a VPC output, but that output does not exist before
the VPC is applied. Units also need to run in the right order.

**Approach:** Connect units and see how Terragrunt plans and orders them. You
will:

- Plan with mock outputs when the `vpc` unit has not been applied.
- Apply `vpc` before `subnet`, confirming each unit individually.
- Inspect how the subnet reads the VPC output and view the dependency graph.
- Clean up the resources from parts 1 and 2.

![subnet reads a mock vpc id at plan and the real id at apply](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/part2_dependency_mock_vs_real.svg)

## 11. Part 2 — dependencies, mock outputs and run order (7 min)

<walkthrough-editor-select-regex filePath="dev/subnet/terragrunt.hcl" regex="^[ \t]*vpc_id[ \t]*=[ \t]*dependency\.vpc\.outputs\.id">dev/subnet/terragrunt.hcl</walkthrough-editor-select-regex>
declares a dependency on `../vpc` and passes its output through:

```hcl
vpc_id = dependency.vpc.outputs.id
```

**Plan:** plan the whole `dev` stack and watch `vpc` finish before `subnet` starts:

```sh
cd "$(tgw-root)/dev"
terragrunt run --all --filter './hello' --filter './tour' --filter './vpc' --filter './subnet' -- plan
```

The run summary should say `4 units`. If `vpc` has no state or outputs,
Terragrunt warns that it is using the configured mock `id = "vpc-mock"`.
Mocks are allowed for `plan` and `validate`, not for `apply`. When real
outputs already exist, plan uses them instead.

**Apply:** apply the VPC before its dependent subnet, confirming each plan:

```sh
cd "$(tgw-root)/dev/vpc"
terragrunt apply
```

Read the real VPC ID from its state; the subnet will consume this output.

```sh
terragrunt output -raw id
```

Move to the subnet unit and approve its apply. Terragrunt reads the VPC
output from the dependency instead of using a mock.

```sh
cd "$(tgw-root)/dev/subnet"
terragrunt apply
```

Read the subnet ID and check that it contains the VPC ID shown above.

```sh
terragrunt output -raw id
```

**Inspect the graph:** `hello` and `tour` were applied in part 1. The subnet id contains the real
VPC id. Return to the stack directory to print the dependency graph:

```sh
cd "$(tgw-root)/dev"
terragrunt dag graph
```

## 12. Clean up (2 min)

**Warning:** These commands automatically destroy the selected resources
without asking for confirmation. Run them only when you are ready to clean up:

```sh
cd "$(tgw-root)/dev" && terragrunt run --all --non-interactive --filter './hello' --filter './tour' --filter './vpc' --filter './subnet' -- destroy -auto-approve
cd "$(tgw-root)/prod" && terragrunt run --all --non-interactive --filter './hello' --filter './tour' -- destroy -auto-approve
```

`dev` had all four units applied; `prod` only ran `hello` and `tour`. Terraform
retains state files after destroy; do not delete them if you need their
history. If you also applied `prod` `vpc` and `subnet`, destroy those in
dependency order too.

## Part 3 — an AWS-shaped environment

**Problem:** Practicing a multi-service AWS configuration against real
infrastructure requires an account and can create costs.

**Approach:** This optional part uses Floci and the AWS provider to explore an
AWS-shaped environment locally, without an AWS account. You will:

- Start the local emulator and configure the shared project settings.
- Deploy VPC, EKS, RDS, S3, and Route 53 units individually in dev and prod.
- Compare the environments, inspect outputs, and clean up.

This part requires Docker and downloads provider binaries. EKS and RDS depend
on the VPC; S3 and Route 53 are independent.

## 13. Start Floci for part 3 (5 min)

Start the pinned local AWS emulator. This step requires Docker and the Docker
Compose plugin; Cloud Shell provides Docker. `make bootstrap` pre-pulls the
images in the background; if that pull has not finished, the first run
downloads them:

```sh
cd "$(tgw-root)"
make floci-start
make floci-status
```

`make floci-start` waits until Floci responds on `127.0.0.1:4566`. It is
safe to run again. If it fails, run `make floci-logs` and check that Docker is
running and ports `4566` and `4500` are free.

**Open the dashboard in Cloud Shell:**

1. Click **Web Preview** <walkthrough-web-preview-icon></walkthrough-web-preview-icon>
   in the Cloud Shell toolbar.
2. Select **Change port**, enter `4500`, and choose **Change and Preview**.
3. Cloud Shell opens the dashboard through its authenticated preview proxy.

Alternatively, print your session's preview URL and click it in the terminal:

```sh
printf 'https://4500-%s\n' "${WEB_HOST:?WEB_HOST is not set; use Web Preview instead}"
```

The preview address is specific to your Cloud Shell session. On a local
machine, open `http://127.0.0.1:4500` instead. Do not use
`http://127.0.0.1:4566/_floci/ui`: that launcher requires access to the
Docker socket, which this setup intentionally does not grant. No AWS
credentials are needed to start Floci.
Floci runs detached, so it remains available after this command finishes.
This setup does not mount Docker's socket; services that need to launch
containers, such as Lambda, cannot run their workloads.

**Tip:** The shared provider cache enabled in step 1 reduces duplicate
provider downloads across units.

Floci stores its data in `~/.local/share/terragrunt-workshop/floci`. Cloud
Shell retains this directory between normal sessions; after the VM is
discarded, run `make floci-start` again. Ephemeral Cloud Shell does not retain
the data.

## 14. Part 3 — set the project (5 min)

> **Before deploying:** Open
> <walkthrough-editor-select-regex filePath="real-world/project.hcl" regex="^[ \t]*project[ \t]*=[^\n]*\n[ \t]*dns_name[ \t]*=[^\n]*">real-world/project.hcl</walkthrough-editor-select-regex>
> and choose values for `project` and `dns_name`. The starter values
> (`tgw` and `workshop.invalid`) work for this exercise.



Use 3–12 lowercase letters, digits or hyphens for `project`, starting
and ending with a letter or digit. Keep the DNS name under `.invalid` so it
cannot be confused with real DNS. Both environments inherit these settings.
Changing them after deployment can replace resources; choose them first.
Route 53 creates a zone per environment, such as
`tgw-dev-use1.workshop.invalid`, with an example `app` record pointing to
the reserved documentation address `203.0.113.10`.

## 15. Compare environments (5 min)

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

**Compare unit code:** no output means the two VPC configurations match.

```sh
cd "$(tgw-root)"
delta --side-by-side --paging=never real-world/live/dev/us-east-1/vpc/terragrunt.hcl real-world/live/prod/us-east-1/vpc/terragrunt.hcl
```

**Compare environment settings:** see which values differ between dev and
`prod`. An exit code of `1` is expected when differences are present.

```sh
delta --side-by-side --paging=never real-world/live/dev/environment.hcl real-world/live/prod/environment.hcl
```

The first diff is empty. The second shows `dev`/`prod` and non-overlapping
CIDRs; its exit code `1` means differences were found. Render each VPC to see
the includes produce (with the starter project) `tgw-dev-use1-vpc` with `10.42.0.0/16` and
`tgw-prod-use1-vpc` with `10.43.0.0/16`:

**Render dev:** show the VPC's merged Terragrunt configuration without applying it.
Look for its dev name and CIDR.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1/vpc"
terragrunt render
```

**Render prod:** show its merged VPC configuration and compare its name and CIDR with
dev's.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1/vpc"
terragrunt render
```

## 16. Deploy dev one unit at a time (15 min)

EKS and RDS depend on the VPC; S3 and Route 53 are independent. Deploy
each unit separately to see the manual ordering. Start with the VPC:

![EKS and RDS depend on VPC; S3 and Route 53 are independent](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/part3_dag_dev_prod.svg)

**Dependency graph:** display the graph to see which units require the VPC.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1"
terragrunt dag graph
```

**VPC:** plan the dev VPC and inspect the proposed local-emulator resources before
applying them.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1/vpc"
terragrunt plan
```

Apply the dev VPC. Review the displayed plan and enter `yes` to approve it.

```sh
terragrunt apply
```

Next, plan and apply EKS and RDS separately. Their dependencies now read the
real VPC outputs; mocks are only allowed for `plan` and `validate`, never
`apply`.

**EKS:** plan dev EKS using the VPC outputs produced by the previous apply.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1/eks"
terragrunt plan
```

Apply dev EKS after reviewing and confirming its proposed changes.

```sh
terragrunt apply
```

**RDS:** plan dev RDS with the VPC dependency's real outputs.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1/rds"
terragrunt plan
```

Apply dev RDS after reviewing and confirming its proposed changes.

```sh
terragrunt apply
```

**S3:** deploy this independent unit. Open the
<walkthrough-editor-open-file filePath="real-world/live/dev/us-east-1/s3/terragrunt.hcl">S3 unit</walkthrough-editor-open-file>
to see its configuration:

Plan the independent dev S3 unit and inspect the proposed bucket settings.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1/s3"
terragrunt plan
```

Apply dev S3 after reviewing and confirming its proposed changes.

```sh
terragrunt apply
```

**Route 53:** plan the independent dev unit. If the plan succeeds, apply it and
confirm the proposed changes.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1/route53" && terragrunt plan
terragrunt apply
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

## 17. Apply prod and compare (15 min)

First plan `prod`'s five units together. Terragrunt follows the dependency
graph and can plan up to two independent units concurrently:

**Plan:** run the prod units together without changing resources. The run summary
shows each unit's result.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1"
terragrunt run --all --parallelism 2 -- plan
```

Plan uses mock VPC outputs if `prod` has no state yet. Apply each unit
interactively: create the VPC first, then EKS and RDS can read its real
outputs. S3 and Route 53 are independent. `run --all apply` automatically
approves changes, so do not use it for this exercise.

**VPC:** apply prod VPC first, reviewing and approving its changes before continuing.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1/vpc"
terragrunt apply
```

**EKS:** apply prod EKS using the newly available prod VPC outputs.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1/eks"
terragrunt apply
```

**RDS:** apply prod RDS using the same prod VPC dependency.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1/rds"
terragrunt apply
```

**S3:** apply the independent prod unit and inspect its bucket changes.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1/s3"
terragrunt apply
```

**Route 53:** apply the independent prod unit and inspect its DNS changes.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1/route53"
terragrunt apply
```

**Compare:** inspect the dev and prod buckets and VPCs in the dashboard.
With the starter project, the bucket names are:

| Environment | Bucket                 |
| ----------- | ---------------------- |
| dev         | `tgw-dev-use1-assets`  |
| prod        | `tgw-prod-use1-assets` |

Each environment has its own names, tags, CIDRs and state; neither deploys
anything to real AWS.

Read the VPC outputs that the other units consume:

Read the dev VPC ID as plain text from the VPC unit's state.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1/vpc"
terragrunt output -raw vpc_id
```

Read dev's public subnet IDs as JSON.

```sh
terragrunt output -json public_subnets
```

Switch to prod's VPC unit and read its VPC ID for comparison.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1/vpc"
terragrunt output -raw vpc_id
```

Read prod's public subnet IDs as JSON and compare them with dev's.

```sh
terragrunt output -json public_subnets
```

## 18. Clean up part 3 (10 min)

**Warning:** These commands automatically destroy resources without asking
for confirmation. Destroy prod in dependency order. Skip this command if you
did not apply prod:

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1" && terragrunt run --all --parallelism 1 --non-interactive -- destroy -auto-approve
```

Once prod cleanup succeeds, destroy dev and stop both Floci and the dashboard.
Stopping containers does not remove Floci's persisted data:

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1"
terragrunt run --all --parallelism 1 --non-interactive -- destroy -auto-approve
cd "$(tgw-root)"
make floci-stop
```

If you put objects in the S3 bucket, remove them before destroying it. If
cleanup fails, leave Floci running, inspect the error, and retry. Do not
delete local state as a workaround; it tracks the resources to remove.

## Extra — implicit and explicit stacks

**Problem:** As the number of units grows, it can be unclear how to group them
and reproduce a stack across environments.

**Approach:** Compare two ways to organize the same units. You will inspect the
existing implicit stacks, generate isolated explicit stacks from a blueprint,
plan them without applying, and clean up the generated files.

![Implicit stacks are discovered; explicit stacks are generated from a blueprint](https://raw.githubusercontent.com/ricardoleal/terragrunt-workshop/main/images/extra_implicit_vs_explicit_stacks.svg)

## 19. Extra — implicit stacks (3 min)

The directories from part 3 already form **implicit stacks**: Terragrunt
discovers their units and builds a dependency graph. Each environment is a
separate stack: in step 16 you ran dev units individually; in step 17 you
planned prod as a stack and applied its units individually.

Display the dev implicit stack's dependency graph.

```sh
cd "$(tgw-root)/real-world/live/dev/us-east-1"
terragrunt dag graph
```

Display the prod graph and compare its dependency structure with dev's.

```sh
cd "$(tgw-root)/real-world/live/prod/us-east-1" && terragrunt dag graph
```

In both graphs EKS and RDS depend on VPC; S3 and Route 53 are independent.
The arrows point from a dependent to its dependency. Compare the unit
configurations and environment settings again if needed.

## 20. Extra — generate explicit stacks (5 min)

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

**Prepare:** create the isolated demo and copy the shared project, environment, region,
and blueprint files for both environments.

**Warning:** Run these lines in order. If `mkdir real-world/stack-demo` fails,
stop before the copy commands to avoid overwriting an existing demo.

```sh
cd "$(tgw-root)"
mkdir real-world/stack-demo
cp real-world/stack-project.hcl real-world/stack-demo/project.hcl
mkdir -p real-world/stack-demo/dev/us-east-1
cp real-world/live/dev/environment.hcl real-world/stack-demo/dev/environment.hcl
cp real-world/live/dev/us-east-1/region.hcl real-world/stack-demo/dev/us-east-1/region.hcl
cp real-world/stack-example.hcl real-world/stack-demo/dev/us-east-1/terragrunt.stack.hcl
mkdir -p real-world/stack-demo/prod/us-east-1
cp real-world/live/prod/environment.hcl real-world/stack-demo/prod/environment.hcl
cp real-world/live/prod/us-east-1/region.hcl real-world/stack-demo/prod/us-east-1/region.hcl
cp real-world/stack-example.hcl real-world/stack-demo/prod/us-east-1/terragrunt.stack.hcl
```

**Generate:** `mkdir` fails if the demo directory already exists; do not overwrite an
unfinished exercise. Generate the dev and prod stacks:

Generate dev's explicit stack from its blueprint. This writes unit
configurations under `.terragrunt-stack`; it does not apply resources.

```sh
cd "$(tgw-root)/real-world/stack-demo/dev/us-east-1"
terragrunt stack generate
```

Generate the prod stack in its own directory, using prod's environment
settings.

```sh
cd "$(tgw-root)/real-world/stack-demo/prod/us-east-1"
terragrunt stack generate
```

**Plan:** each `.terragrunt-stack` directory contains the same five units. Start Floci
again if step 18 stopped it, and plan dev:

Start Floci from the repository root and wait for it and the dashboard to
become ready.

```sh
cd "$(tgw-root)"
make floci-start
```

Plan the generated dev units one at a time in dependency order. This does
not apply the plan.

```sh
cd "$(tgw-root)/real-world/stack-demo/dev/us-east-1"
terragrunt stack run --parallelism 1 -- plan
```

The plan uses mocks for EKS and RDS when the generated VPC has no outputs.
`stack run` regenerates the units before running, so edit the blueprint or
source units, not the generated files. Plan prod separately and compare its
names and CIDR:

Plan the generated prod units without applying them; compare the resulting
names and CIDR with dev's plan.

```sh
cd "$(tgw-root)/real-world/stack-demo/prod/us-east-1"
terragrunt stack run --parallelism 1 -- plan
```

**Plan only.** The generated units have separate state paths under
`.state/real-world/stack-demo/` and a distinct project prefix from the live
units. The prefix is not globally unique across separate workshop copies.
Do not apply or import this example. Generated stacks are also discovered by
broader `run --all` commands, so clean them up before running commands across
the repository.

## 21. Extra — clean generated stacks (2 min)

`terragrunt stack clean` removes generated files, not resources or state. This is safe
here because the example was plan-only. Do not delete state as a substitute
for destroying applied resources. The following command automatically removes
the generated files and demo blueprints without prompting.

```sh
cd "$(tgw-root)" && (set -e; for env in dev prod; do terragrunt stack clean --working-dir "real-world/stack-demo/$env/us-east-1" --non-interactive; rm "real-world/stack-demo/$env/us-east-1/terragrunt.stack.hcl" "real-world/stack-demo/$env/us-east-1/region.hcl" "real-world/stack-demo/$env/environment.hcl"; rmdir "real-world/stack-demo/$env/us-east-1" "real-world/stack-demo/$env"; done; rm real-world/stack-demo/project.hcl; rmdir real-world/stack-demo; make floci-stop)
```

If a plan or cleanup fails, inspect the error and finish cleanup before
continuing. If you applied anything despite the warning, destroy it using
its own generated stack and state before cleaning the generated files.

## Conclusion

<walkthrough-conclusion-trophy></walkthrough-conclusion-trophy>

This tutorial is the workshop. The README contains setup and reference links.

<walkthrough-editor-open-file filePath="README.md">Open the workshop README</walkthrough-editor-open-file>

[![GitHub repository: terragrunt-workshop](https://img.shields.io/badge/GitHub-terragrunt--workshop-181717?logo=github&logoColor=white)](https://github.com/ricardoleal/terragrunt-workshop)

[![GitHub profile: ricardoleal](https://img.shields.io/badge/GitHub-ricardoleal-181717?logo=github&logoColor=white)](https://github.com/ricardoleal)

[![LinkedIn: lealricardo](https://img.shields.io/badge/LinkedIn-lealricardo-0A66C2)](https://www.linkedin.com/in/lealricardo/)
