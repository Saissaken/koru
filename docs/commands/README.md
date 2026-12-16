# Command rows, one file per area

A new command area lists its commands in a file of its own here, named after the group, like
`watch.md`, with the same columns as the "All commands" table in `COMMANDS.md`:

```
| Id | Arguments | What it does |
|---|---|---|
| `watch.add` | `id?` | Watches the current page for changes |
```

`CommandDocsTests` fails when a command is in no file, and the website reads these rows with
the rest. Commands of the older areas keep their rows in `COMMANDS.md`.
