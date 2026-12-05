# Terragrunt Workshop: From Copied Directories to Clean Terragrunt

Learn Terragrunt through the
[step-by-step Cloud Shell tutorial](cloudshell-tutorial.md).

- **Part 0:** Install pinned tools and prepare the provider cache.
- **Parts 1 and 2:** Compare duplicated Terraform, reuse shared configuration,
  work through `find_in_parent_folders` and path/value functions, then connect
  units with dependencies and mock outputs.
- **Part 3:** Deploy an AWS-shaped environment with public Terraform modules
  through the local Floci emulator.
- **Extra:** Compare implicit and explicit Terragrunt stacks.

Parts 1 and 2 use local state and `hashicorp/random`; no cloud account,
credentials, or Docker are required. Optional Part 3 requires Docker and Docker
Compose. Downloads are needed for tools, the Terraform provider, and the Floci
images.

## Start the tutorial

[![Open in Cloud Shell](https://gstatic.com/cloudssh/images/open-btn.svg)](https://ssh.cloud.google.com/cloudshell/open?cloudshell_git_repo=https://github.com/ricardoleal/terragrunt-workshop&cloudshell_git_branch=main&cloudshell_workspace=.&cloudshell_tutorial=cloudshell-tutorial.md&cloudshell_open_in_editor=README.md&show=ide%2Cterminal)

Or clone the repository and launch the tutorial from Cloud Shell:

```bash
git clone https://github.com/ricardoleal/terragrunt-workshop.git
cd terragrunt-workshop
cloudshell launch-tutorial cloudshell-tutorial.md
```

On a local machine, open [cloudshell-tutorial.md](cloudshell-tutorial.md) in
your Markdown viewer and follow the same commands. The first step installs
the pinned tools with `make bootstrap`.

## Setup

Run setup from the repository root:

```bash
make bootstrap
export PATH="$HOME/.local/bin:$PATH"
make check
```

`make bootstrap` installs `tenv`, pinned Terraform and Terragrunt versions,
`git-delta`, and the sample secrets tools. It also enables Terragrunt provider
caching and, on suitable Docker hosts, prepares the optional Floci images.
Reload the shell after bootstrap to activate the workshop settings:

```bash
source ~/.bashrc
```

Local setup guidance is in [docs/platforms.md](docs/platforms.md).

## Repository

```text
cloudshell-tutorial.md   complete workshop
baseline/                duplicated Terraform comparison
root.hcl, tour.hcl       shared Terragrunt configuration
dev/, prod/              Terragrunt units
modules/                 Terraform modules used by those units
data/                    sample files and encrypted demo secrets
floci.compose.yml        local AWS emulator and dashboard
real-world/project.hcl   shared Part 3 project and DNS settings
real-world/live/         Part 3 dev and prod dependency graphs
real-world/stack-example.hcl  plan-only explicit stack blueprint
real-world/stack-project.hcl  separate naming for the stack exercise
scripts/                 setup and validation helpers
docs/                    supplementary reference
```

## Checks

```bash
make check
make fmt-check
make versions-check
make tutorial-check
make validate
```

Use `make help` to list all setup, validation, formatting, cleanup, and Floci
targets.

The tutorial includes cleanup instructions. State can contain decrypted demo
secrets, so keep it local and never use real secrets in the exercise.

Use `make flush` to remove Terraform and Terragrunt caches, or
`make flush-docker` to also stop Floci and remove its images. Neither command
removes state or the persistent Floci data directory.

`make floci-start` starts the emulator and checks readiness; `make floci-stop`
stops it without deleting its data. The dashboard is at
<http://127.0.0.1:4500> (use Web Preview on port 4500 in Cloud Shell).
It does not configure real AWS credentials or create AWS resources.

## Reference

- [Introduction paper](https://www.ricardoleal.me/workshops/terragrunt-functions/)
- [Platforms and setup](docs/platforms.md)
- [Instructor guide](docs/instructor-guide.md)
- [Cheat sheet](docs/cheat-sheet.md)
- [Troubleshooting](docs/troubleshooting.md)

## License

MIT. See [LICENSE](LICENSE).
