# Command rows, one file per area

Every command has one row here, in the file of its area, named after the group or the feature,
like `watch.md` or `pinned-tabs.md`, with these columns:

```
| Id | Arguments | What it does |
|---|---|---|
| `area.verb` | `id?` | What the command does, in one line |
```

`CommandDocsTests` fails when a command is in no file, and the website reads these rows to
build its command reference. A new area gets a file of its own; one area lives in one file.
