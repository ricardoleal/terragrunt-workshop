# Instructor guide

For whoever is running the session. Attendees do not need this file.

## Before the session

**One week before**

- [ ] Clone the repository on the same OS the room will use and run
      `make check`, `make validate`.
- [ ] If the room is remote or laptops are locked down, decide whether to
      run the session in Google Cloud Shell. Share the **Open in Cloud Shell**
      link (right-click the README badge and copy the link address). It
      clones the repo, opens the editor, and starts the sidebar tutorial.
      Attendees then run `make bootstrap` and `make check`. See
      [`platforms.md`](platforms.md) for the details, including what survives
      a reconnect.
- [ ] Walk the sidebar yourself once, end to end. It is the guided path
      attendees will follow, with every file and command. `make
      tutorial-check` validates its snippets in CI, so if you edit the
      solutions, run it before publishing.
- [ ] Confirm the room has working internet for the first
      `terraform init` (provider download, ~5 MB) and, if you run chapter 6,
      for `make emulator` (~75 MB, first run only). After that the labs are
      offline-capable.
- [ ] Decide whether you are running the optional chapters 5 and 6.
- [ ] If you run chapter 6, rehearse it once on the same OS the room will
      use: `make emulator`, then `make solution CH=06` and
      `cd live && terragrunt run --all --non-interactive -- apply`, then
      `make emulator-ls`. That downloads and caches both binaries, so the
      room does not wait on a 75 MB download mid-session.
- [ ] Send attendees the README and the prerequisites, so nobody spends
      the first ten minutes installing Terraform.

**Ten minutes before**

- [ ] `make clean` in your demo checkout, so you start from a blank slate.
- [ ] `make solution CH=02` ready in a separate terminal, for rescuing
      people.
- [ ] Terminal font size large enough to read from the back.
- [ ] Have `docs/cheat-sheet.md` open in a browser tab or printed.

## Timing

| Clock | Chapter                                                            | Hard stop |
| ----- | ------------------------------------------------------------------ | --------- |
| 0:00  | Welcome, `make check`, repo tour                                   | 0:05      |
| 0:05  | [The problem](00-the-problem.md)                                   | 0:15      |
| 0:15  | [Setup](01-setup.md) — merge with the welcome if the room is ready | 0:18      |
| 0:18  | [First unit](02-first-unit.md)                                     | 0:35      |
| 0:35  | [DRY with includes](03-dry-with-includes.md)                       | 0:55      |
| 0:55  | [Dependencies](04-dependencies.md)                                 | 1:15      |
| 1:15  | [Orchestration](05-orchestration.md) — optional                    | 1:35      |
| 1:35  | [Backends](06-backends.md) — optional                              | 1:50      |
| 1:50  | Wrap-up, next steps, questions                                     | 2:00      |

**If you are more than 10 minutes behind at 0:55**, cut chapter 5 and
chapter 6 to a live demo. The workshop still lands: chapter 4 is where the
"aha" happens, and chapter 6 is where the production story lands.

**If you are ahead of schedule**, add the optional exercises:
the `--graph` demo in chapter 5, or let the room drive the S3 swap in
chapter 6 while you narrate.

**Chapter 6 needs the emulator pre-warmed.** It is a 75 MB download on the
first run. Either have everyone run `make emulator` during setup (chapter 1
step 4), or do it yourself in the ten minutes before the session and let the
room use `make solution CH=06`.

**tenv is the runtime.** `make bootstrap` installs tenv and its two proxies,
then seeds 1.16.4 / 1.1.6 straight from the vendors' download URLs — no GitHub
API, so a room behind one NAT is fine. If an attendee pins a different version
mid-session, that goes through `api.github.com`: have `TENV_GITHUB_TOKEN`s
ready, or pre-seed the new pair on the room image with
`tenv tf detect --install` and `tenv tg detect --install`.

## The narrative, in one paragraph

Terraform has no opinion about repetition across root modules. Teams copy
directories, and copies drift. Terragrunt's answer is not a new language:
it is a wrapper that lets one configuration file own the backend, the
providers, and the version pins for many units. Once units are that cheap,
you can have one per service *and* per environment, which gives you small
blast radii and a dependency graph you can execute in order. Say this at
the start, and again at the end.

## Talking points by chapter

**Chapter 0 — the problem.** Do not rush the diff. The lesson is that the
two files differ in exactly two lines *today*, and nobody notices when it
becomes three. Ask the room: "who has a `prod` folder that was copied from
`dev` eighteen months ago?" Most hands go up.

**Chapter 1 — setup.** Keep it to three minutes. The only thing worth
explaining is `.terragrunt-cache`, because it explains every confusing
thing that follows.

**Chapter 2 — first unit.** The aha here is the six-line file. Point out
that `terragrunt apply` is `terraform apply` — Terragrunt does not hide the
confirmation. Then show that there is no state file: that is the hook for
chapter 3. Do not explain `get_repo_root()` in depth; just say it avoids
counting `../`.

**Chapter 3 — includes.** This is the chapter. Slow down. Three things to
land:

1. `path_relative_to_include()` turns the directory layout into data. The
   environment is *not* a value anyone can forget to change.
2. The two `terragrunt.hcl` files are byte-identical. Run `diff` on them in
   front of the room.
3. `terragrunt render` is the debugging tool they will use forever.

The `required_providers` tradeoff (central pinning vs per-module pinning)
is worth 60 seconds. It is the first question experienced Terraform users
ask.

**Chapter 4 — dependencies.** Let the cold-start failure happen. Resist the
urge to pre-empt it; the error message is the lesson. When you add
`mock_outputs`, emphasise
`mock_outputs_allowed_terraform_commands`: mocks for `plan`, never for
`apply`. Ask why. Someone will say "because you'd create fake
infrastructure", which is the right answer.

**Chapter 5 — orchestration.** Show `find` and `dag graph` before
`run --all`, so the graph is visible before it executes. Then point at the
order in the apply output. Skip the filter syntax if time is short; tell
them it exists and it is in the cheat sheet.

**Chapter 6 — backends.** The one slide that matters is the diff: local to
S3 changes one block and zero units. The emulator makes it real: Terraform is
talking the S3 API, and the only unusual settings are the endpoint and the
four `skip_*` flags, which exist because the emulator has no STS. Show the
four objects in the bucket — one per unit — then destroy and show that the
order reverses. Finish with Stacks as "the thing to read next", not as
something you are hiding from them.

If the emulator misbehaves in front of the room, fall back to
`make solution CH=05` and walk the S3 block on the slide. Do not debug it
live; the point is the block, not the emulator.

## Rescuing a stuck attendee

Do not debug at their keyboard. Three commands, in order:

```bash
terragrunt render            # is the config what they think it is?
terragrunt find              # does Terragrunt see the units they expect?
rm -rf .terragrunt-cache     # is the cache stale?
```

If it is still broken after 60 seconds, reset them:

```bash
make solution CH=04
```

They lose their typing, not their learning. Keep the room moving.

## Failures that hit the whole room at once

| Failure                         | Cause                                          | Fix                                                                                                                                   |
| ------------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `get_repo_root` fails           | Someone downloaded a ZIP                       | Clone properly, or switch to relative `source` paths                                                                                  |
| Provider download timeouts      | Venue wifi / proxy                             | One person downloads, then share `~/.terraform.d/plugin-cache`; or set `TF_PLUGIN_CACHE_DIR` for `init` only, **not** for `run --all` |
| `run --all` appears to hang     | Interactive prompt about external dependencies | Always use `--non-interactive`                                                                                                        |
| Everyone's names look identical | They copied `terraform.tfstate` between units  | `make clean`, then re-apply                                                                                                           |
| `make` missing on Windows       | WSL not installed or Git Bash                  | Run the underlying commands directly; `scripts/check.sh` works in Git Bash                                                            |
| `make emulator` port 4566 busy  | A leftover emulator, or another tool           | `make emulator-down`; check `curl 127.0.0.1:4566/_fakecloud/health`                                                                   |
| 75 MB download stalls the room  | Chapter 6 run cold                             | Pre-warm it before the session, or pair up: one attendee downloads, others copy the binaries                                              |

## Exercises for fast finishers

- Add a third environment (`live/stage`) without writing a new
  `terragrunt.hcl`: symlink or copy the directory and explain why it still
  works.
- Add `expose = true` and a `team` local in `root.hcl`, then consume it in
  a unit.
- Change the provider version in `root.hcl` and watch every unit pick it up
  on the next `plan`.
- Break the dependency on purpose: point `config_path` at a non-existent
  directory and read the error.
- Run `terragrunt find --filter 'reading=root.hcl'` and explain why it
  matches every unit.
- Point an AWS CLI or SDK at `http://127.0.0.1:4566` with dummy credentials
  and list the bucket: the emulator is not a Terraform mock, it is an S3 API.

## Closing (last 5 minutes)

Ask three questions out loud:

1. Where is the backend configured now?
2. What determines which environment a unit is in?
3. What happens if you add a new unit tomorrow — how many lines?

If the room can answer those, the workshop worked.

Then point at:

- `docs/cheat-sheet.md` — the page to keep
- `solutions/05-final` — the finished repository
- Terragrunt Stacks — the next thing to read
- This repository's CI — `terragrunt hcl fmt --check` and
  `terragrunt hcl validate --all` are the two checks worth copying into
  their own pipeline on Monday

## Maintaining this repository

The reference solution is `solutions/05-final`, and
`solutions/06-remote-state` is the same repository with the S3 `remote_state`
block in `root.hcl`. If you change `modules/`, `root.hcl`, or any unit, change
it in `solutions/05-final`, then propagate:

```bash
for f in dev/hello/terragrunt.hcl prod/hello/terragrunt.hcl \
         dev/app/terragrunt.hcl prod/app/terragrunt.hcl; do
  cp "solutions/05-final/$f" "solutions/04-dependencies/$f"
  cp "solutions/05-final/$f" "solutions/06-remote-state/$f"
done
cp solutions/05-final/dev/hello/terragrunt.hcl  solutions/03-dry-with-includes/dev/hello/terragrunt.hcl
cp solutions/05-final/prod/hello/terragrunt.hcl solutions/03-dry-with-includes/prod/hello/terragrunt.hcl
cp solutions/05-final/README.md solutions/06-remote-state/README.md
```

`solutions/06-remote-state/root.hcl` is the only file that differs from
`solutions/05-final` on purpose: keep the S3 `remote_state` block there, and
apply other `root.hcl` changes by hand.

Then, before committing:

```bash
make fmt
make validate
make versions-check
```

CI runs the same two checks. If `make validate` passes locally, the
workshop still works.
