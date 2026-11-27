# Troubleshooting

Workshop steps are in the [Cloud Shell tutorial](../cloudshell-tutorial.md).

## Tools

### `make: command not found`

Install `make`, or run checks directly:

```bash
bash scripts/check.sh
python3 scripts/check-tutorial.py
```

### `terragrunt: command not found` after bootstrap

Add the install directory to this shell or open a new terminal:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### Wrong Terraform or Terragrunt version

Check active executables and repository pins:

```bash
command -v terraform terragrunt
cat .terraform-version .terragrunt-version
tenv tf detect
tenv tg detect
```

Run `make bootstrap` to install the repository-pinned versions. If another
binary appears earlier on `PATH`, put `~/.local/bin` first.

### Bootstrap or provider download fails

Bootstrap and the first `terraform init` need outbound HTTPS. Check proxy
settings and retry:

```bash
export HTTPS_PROXY=http://proxy.example.com:8080
make bootstrap
```

The provider install may fail separately from bootstrap; retry the Terragrunt
command after network access is restored.

## Floci

`make floci-start` requires a running Docker daemon, the Compose plugin, and
free ports `127.0.0.1:4566` and `127.0.0.1:4500`. If it fails, check:

```bash
docker info
docker compose version
make floci-status
make floci-logs
```

Resolve any port conflict before retrying. Floci uses a persistent directory
under `$HOME`; `make floci-stop` does not delete it. No AWS credentials are
needed for startup. Open the dashboard on port 4500, not `/_floci/ui` on
port 4566: the latter attempts to launch a container through Docker's socket.
The Docker socket is not mounted: Floci services that launch containers,
including Lambda, cannot run their workloads with this setup.

## Disk space

### `no space left on device`

Provider binaries can consume substantial disk space. Check available space
and find provider directories before removing them:

```bash
df -h . /tmp "$HOME"
find real-world/live -type d -path '*/.terragrunt-cache/*/.terraform/providers' -print
```

From the repository root, and with no Terragrunt or Terraform commands running,
remove only those provider directories if you need to reclaim space:

```bash
find real-world/live -type d -path '*/.terragrunt-cache/*/.terraform/providers' -prune -exec rm -rf -- {} +
```

The next initialization reinstalls the providers. Do not remove entire
`.terragrunt-cache` or `.terraform` directories without checking for local
state or other data first.

If space is still short, find what else is using the disk:

```bash
docker system df
du -sh ~/.[!.]* ~/* 2>/dev/null | sort -h | tail
```

`make bootstrap` enables `TG_PROVIDER_CACHE=1` in new shells. In the current
shell, run `unset TF_PLUGIN_CACHE_DIR` and `export TG_PROVIDER_CACHE=1`.
Terragrunt's provider cache supports parallel initialization; Terraform's
`TF_PLUGIN_CACHE_DIR` does not. Remove any independently configured
`TF_PLUGIN_CACHE_DIR` setting from your shell startup files before opening a
new shell. Set `TG_PROVIDER_CACHE=0` to opt out.

## Terragrunt configuration and dependencies

### `find_in_parent_folders` cannot find a file

Run from the unit directory and check that the requested file exists above
it. `terragrunt render` shows the merged configuration:

```bash
cd dev/hello
terragrunt render
```

### Dependency output is missing during plan

Use the dev stack's `terragrunt run --all ... -- plan` command from stop 10.
The `subnet` dependency allows mock outputs for `plan` and `validate`, so it
can plan before `vpc` has state. Apply the stack with `run --all`; Terragrunt
applies `vpc` first, then passes its real output to `subnet`.

If applying a single dependent unit, apply its dependency first. Mocks are not
configured for apply.

### State appears in an unexpected location

State is local and per unit. The path is derived from
`path_relative_to_include()` in `root.hcl`. From the repository root,
inspect it with:

```bash
find .state -name '*.tfstate' | sort
```

Do not delete `.state` until you no longer need the applied resources/state.

## SOPS + age

### Tour prints the bootstrap fallback instead of sample secrets

From the repository root, bootstrap the local key and encrypted sample, then
export the key path in the same shell used for Terragrunt:

```bash
./scripts/sops-bootstrap.sh
export SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt"
```

Re-apply `dev/tour`. The fallback means decryption failed or the encrypted
file is missing; check the key path and rerun bootstrap. The plaintext sample
is ignored by git and should remain local.

## Clean up

The tutorial lists explicit destroy commands for the units used in the
exercise. Keep state files until you no longer need them.
