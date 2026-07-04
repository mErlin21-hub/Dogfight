# Contributing

## Commit policy

Every commit must include:

1. At least one documentation update in a Markdown file.
2. A `VERSION` update at the repository root.

The repository enforces this rule with a pre-commit hook, so commits will fail if either requirement is missing.

## Versioning

- `VERSION` uses semantic versioning.
- Bump the version for every commit, even for small changes.
- Keep the root README and relevant feature docs in sync with the code being committed.