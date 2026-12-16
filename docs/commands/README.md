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

One area lives in one place. To add rows to an area still in `COMMANDS.md` past the limit, move
all of that area's rows here first. The table in `COMMANDS.md` is legacy and only shrinks.
