# Migrations

A migration is a one-time script in the `migrations/` folder of the Archon
checkout at `~/projects/personal/mrzli/archon`. It removes or converts something
an earlier configuration left behind. Setup never runs migrations. When it
finishes, it says how many are waiting.

```bash
archon migrate run
archon migrate status

# Short form
arc migrate run
```

`archon migrate run` runs each migration this machine has not run yet, in the order
of their file names. Migrations use this terminal, so they can print output and
ask for a password. Each is recorded as soon as it succeeds. When one fails, or
you interrupt it, the command stops, and the next run starts again with that one.

`archon migrate status` lists the waiting migrations, and the finished ones with
the local time they finished. It runs nothing.

The command needs Bash and whatever each migration uses. A migration's file name
is the date it was added followed by what it does, such as
`2026-12-29-uninstall-auto-import.sh`. A `.sh` file without a date is an error,
and nothing runs. Other files are ignored.

Each machine keeps its record in
`${XDG_STATE_HOME:-~/.local/state}/archon/migrations.json`. Migrations are
identified by file name, so a renamed one runs again.
