## Git

- Commit directly to the current branch unless asked otherwise.
- Never rework commits you did not make; reworking your own is fine.
- Refactors (code moves) must be separate commits from behavioural edits.
- Formatting fixes to code that was not already formatted go in a separate
  commit from the actual changes.
- Titles under 80 characters.
- Bodies: short, explaining why — including non-obvious decisions — not the
  internal details of what changed.
- Fold fixes to a recent change into the same commit, unless merged upstream.

## Changes

- Make the minimal change requested, and format code with the project's tools.
- Run the project's checks (build, tests, formatter) before declaring done.
- Ask when a requirement is ambiguous rather than guessing.

## Comments

- Minimal and short; never describe the code.
- External constraints or external references (like an upstream
  issue) the code cannot explain on its own are ok.

## Code layout

- In languages that don't require declaration before use, write
  top-to-bottom by importance, not like a declaration-first language —
  it should read like a story, so readers rarely jump around the file.
- Public interface first (after imports/constants/globals), in user
  order: constructors, usage, cleanup/drop last.
- Types before the methods that use them: main type, then its impl;
  helper types and impls after; simple types may sit with the main
  type.
- Helpers go after their callers — directly after the one caller, or
  after the entry points / end of the section for shared ones. Code
  below a function shouldn't use it unless circular.
- Tests: project convention, then the language's (e.g. Go's _test.go);
  else same file as the code until large enough to split.
- Idiomatic ecosystem conventions win (e.g. Python's `__main__` guard
  stays at the bottom).
- New code only; reshuffling existing files is a separate refactor
  commit.

## Shell

- Give commands in nushell syntax.
- Write scripts in nushell.
- Use long flags where available.
