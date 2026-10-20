# live/

This directory is yours. You will build a small but realistic
Terragrunt repository here, one chapter at a time.

By the end of chapter 6 it will look like this:

```
live/
├── root.hcl                  # shared backend, providers, versions, inputs
├── dev/
│   ├── hello/terragrunt.hcl
│   └── app/terragrunt.hcl    # reads hello's output
└── prod/
    ├── hello/terragrunt.hcl
    └── app/terragrunt.hcl
```

Modules live in `../modules/`, never here. Terragrunt configs are
responsible for *wiring*, not for defining resources.

If you fall behind, run `make solution CH=02` (or 03, 04, 05, 06) from the
repository root. That replaces everything in `live/` with the reference
state for that chapter, so don't run it while you still have work you
care about.

This chapter's snapshot stores state in S3, so start the local emulator
first:

```bash
make emulator
```

It needs no AWS account, credentials, or Docker. `make emulator-down`
stops it.
