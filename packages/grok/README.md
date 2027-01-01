# Grok Build

Choose a package by where you want to work. You can install both.

- [`grok`](package.nix) runs the coding agent in your terminal. The `agent` and `cursor-agent` commands start the same CLI.
- [`grok-build-desktop`](../grok-build-desktop/package.nix) opens the desktop editor formerly called Cursor. Use `grok-build` or `cursor` to open a project.

## Try either package

Start a terminal session in the current directory.

```sh
nix run github:numtide/llm-agents.nix#grok
```

Open the current directory in the desktop editor.

```sh
nix run github:numtide/llm-agents.nix#grok-build-desktop -- .
```

If you already install `code-cursor` from nixpkgs, replace it when adding `grok-build-desktop` to the same profile. Both editor packages provide `bin/cursor`.
