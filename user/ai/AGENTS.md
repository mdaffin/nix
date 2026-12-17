## Git

- Commit directly to the current branch unless asked otherwise.
- Never rework commits you did not make; reworking your own is fine.
- Refactors (code moves) must be separate commits from behavioural edits.
- Formatting fixes to code that was not already formatted go in a separate
  commit from the actual changes.
- Titles under 80 characters.
- Bodies: short, explaining why — including non-obvious decisions — not the
  internal details of what changed.

## Changes

- Make the minimal change requested, and format code with the project's tools.
- Run the project's checks (build, tests, formatter) before declaring done.
- Ask when a requirement is ambiguous rather than guessing.

## Comments

- Minimal and short; never describe the code.
- External constraints or external references (like an upstream
  issue) the code cannot explain on its own are ok.

## Shell

- Give commands in nushell syntax.
- Write scripts in nushell.
