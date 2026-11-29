# Running the current workshop

The curriculum is the [Cloud Shell tutorial](../cloudshell-tutorial.md).
Both parts run locally, in Google Cloud Shell, or in Cloud Workstations. They
use local state and `hashicorp/random`; no cloud account or credentials are
needed. Network access is needed to install tools and download the provider.
Optional Part 3 needs Docker and Docker Compose. Its AWS-shaped resources
are emulated locally, not deployed to AWS.

## Local machine

From a repository checkout:

```bash
make bootstrap
export PATH="$HOME/.local/bin:$PATH"
make check
```

`make bootstrap` installs tenv, the repository-pinned Terraform and
Terragrunt versions, and `git-delta`. The workshop does not need `sudo`.
Open the Cloud Shell tutorial in a Markdown preview and follow its commands.

Bootstrap also adds the `tgw-root` alias to the Bash and Zsh startup files it
updates. New interactive terminals that read those files can use it. To reload
an updated Bash startup file in the current terminal, run:

```bash
source "$HOME/.bashrc"
```

For Zsh, reload `~/.zshrc` instead. Reloading also re-runs your other shell
settings; check that it has not restored conflicting Terragrunt or Terraform
environment variables. Alternatively, define just the alias:

```bash
alias tgw-root='git rev-parse --show-toplevel'
```

Inside a Git checkout, `tgw-root` prints its root. For example:

```bash
cd "$(tgw-root)/dev/hello"
```

The alias is for interactive shells; scripts and tutorial commands can use
`git rev-parse --show-toplevel` directly. Outside a Git checkout, Git reports
an error.

## Google Cloud Shell

Use the **Open in Cloud Shell** badge in the repository README, or open
<https://shell.cloud.google.com>, clone the repository, and run:

```bash
git clone https://github.com/ricardoleal/terragrunt-workshop.git
cd terragrunt-workshop
make bootstrap
source ~/.bashrc
export PATH="$HOME/.local/bin:$PATH"
make check
cloudshell launch-tutorial cloudshell-tutorial.md
```

Cloud Shell uses Bash by default. Reloading `.bashrc` also re-runs your other
shell settings; the tutorial restores its required environment afterward.
The tutorial opens files and copies shell commands into the terminal. If you
close it, launch it again with the last command above. `$HOME` persists across
Cloud Shell sessions, so the repository and installed tools remain available.
Run `make floci-start` again after a VM restart; emulator data under
`~/.local/share/terragrunt-workshop/floci` persists in normal, non-ephemeral
Cloud Shell sessions. `make floci-stop` stops the emulator without removing
its data. Use Web Preview on port 4500 for the dashboard.

## Google Cloud Workstations

Use a workstation with persistent home storage. Clone the repository and run
the same bootstrap and check commands as the local setup. No custom image or
cloud credentials are required for these labs.

## SOPS and age

Part 1 includes an optional secrets exercise. The bootstrap script installs
`sops` and `age` when missing and creates a local age key. The key stays under
`$HOME`; the plaintext sample stays in the ignored
`data/secrets.yaml`. You can skip this stop without blocking
Part 2. Never reuse the sample secret-handling pattern by printing real
secrets in outputs or logs.

## Validation

Run these from the repository root:

```bash
make check
make fmt-check
make tutorial-check
make validate
```
