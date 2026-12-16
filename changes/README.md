# Changes waiting for the next build

Each pull request adds its release-note lines in a file of its own here, named after the
branch or feature, like `history.md`:

```
- New: History. ⌘T finds pages you visited.
```

Same rules as `RELEASE_NOTES.md`: one line per change a person would notice, starting with
`New:`, `Improved:` or `Fixed:`. The release moves them under its build number and deletes the
file, so parallel pull requests never touch the same lines.
