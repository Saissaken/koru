## File viewer

- A tab that opens a Markdown, JSON, CSV/TSV or source code file, from the web or from your Mac,
  shows it formatted instead of as plain text:
  - **Markdown** rendered: headings, lists and task lists, tables, quotes, links, images and code
    blocks with colors. Front matter shows as code.
  - **JSON** as a tree: objects and arrays fold and unfold, with their size; deep levels start
    folded, and long arrays show 500 items at a time.
  - **CSV and TSV** as a table with the first row as its header, numbers aligned right.
  - **Code** with colors for about 15 languages (Swift, JavaScript and TypeScript, Python, Go,
    Rust, C and C++, C#, Java and Kotlin, Ruby, PHP, shell, SQL, CSS, YAML), in light and dark.
- The **Raw** button at the top right, or ⌘T "Show File Raw or Formatted" (`viewer.toggleRaw`),
  shows the file's own text and back.
- Koru decides by the file's type (`text/markdown`, `application/json`, `text/csv`…) and, for
  plain text and files from disk, by its extension. It only formats the browser's own plain text
  view of a file: web pages are never touched, and the script returns at once on them. JSON that
  doesn't parse and files over 5 million characters stay as they are.
- What a file holds is shown, never run: its HTML is escaped, and its links and images keep only
  web, mail and relative addresses, checked the way the browser reads the address (a control
  character before `javascript:` doesn't hide it).
- It's a feature (Settings › Features › File viewer) and runs in Koru's own content world.
