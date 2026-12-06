# VS Code Extension for .manim and .anim

The extension lives in this repository, in `vscode/`. It gives `.manim` and `.anim` files syntax
highlighting, a language configuration, and a client for the language server built from `lsp/`.

## Layout

```
vscode/
├── package.json                  # manifest (name "multianim", publisher bh213)
├── language-configuration.json   # comments, brackets, auto-closing, folding, indentation
├── syntaxes/
│   ├── multianim.tmLanguage.json # source.multianim, for .manim
│   └── anim.tmLanguage.json      # source.anim, for .anim
├── src/extension.ts              # the language client
├── server/server.js              # the language server: a committed copy of lsp/bin/server.js
├── build.js                      # npm run build
├── drift-check.js                # npm run drift-check
├── sync-check.js                 # npm run sync-check
├── install-local.ps1             # build, package and install into local VS Code profiles
├── tsconfig.json
└── .vscodeignore
```

## Manifest

`package.json` contributes two languages, both using `language-configuration.json`:

| Language id | Aliases | Extension | Grammar scope |
|-------------|---------|-----------|---------------|
| `multianim` | MultiAnim, manim | `.manim` | `source.multianim` (`syntaxes/multianim.tmLanguage.json`) |
| `anim` | Anim, State Animation | `.anim` | `source.anim` (`syntaxes/anim.tmLanguage.json`) |

`main` is `./out/extension.js` (bundled by `build.js`). There are no `activationEvents`: VS Code
activates the extension from its language contributions. The one runtime dependency is
`vscode-languageclient` ^9; the engine is `vscode` ^1.87.

## Client (`src/extension.ts`)

`activate` starts `server/server.js` under Node over stdio, as `LanguageClient`
`manimLanguageServer` ("MultiAnim Language Server"), for `file` documents of the languages
`multianim` and `anim`, and watches `**/*.{manim,anim}`. It logs its version and build time to the
"MultiAnim" output channel. `deactivate` stops the client.

## Language server

The server is Haxe compiled to JavaScript: `haxe lsp/lsp-server.hxml` (main
`manim.lsp.ManimLanguageServer`, `-D noheaps`: the parsers without Heaps) writes `lsp/bin/server.js`.
A `.manim` file is parsed by the library's own `MacroManimParser` (`ManimAnalyzer`), so its
diagnostics are the engine's parse errors. A `.anim` file is checked by `AnimParserLsp`
(`AnimAnalyzer`), a lighter validator in `AnimParser.hx` that tokenizes with the engine's lexer and
checks the structure and top-level keywords, not everything the full parser does. Keyword
completions and hover come from `ManimKeywordInfo` and `AnimParser`'s `AnimKeywordInfo` table.

Capabilities, for both file kinds unless noted:

- Diagnostics, on open, change (full text sync) and save
- Completions (trigger characters `$`, `#`, `@`, `:`, `(`)
- Hover
- Document symbols
- Go to definition, `.manim` only: `$name` to its parameter, `#name` to the named element

LSP tests: `haxe lsp/test-lsp.hxml`, then `node lsp/bin/test.js`.

## Building

In `vscode/`:

- `npm run build` (`build.js`): runs `haxe lsp/lsp-server.hxml` from the repo root, copies
  `lsp/bin/server.js` to `vscode/server/server.js`, then bundles `src/extension.ts` with esbuild into
  `out/extension.js`, stamping the build time.
- `npm run package`: `build`, then `vsce package`.
- `npm run drift-check` (`drift-check.js --build`): rebuilds the server and compares it with the
  committed `vscode/server/server.js`, ignoring line endings (the files' own, and `\r\n` escapes
  inside string literals). Anything else that differs fails. `node vscode/drift-check.js` without
  `--build` compares against an existing `lsp/bin/server.js`.
- `npm run sync-check` (`sync-check.js`): lists keywords the parser (`MacroManimParser.hx`:
  `isKeyword(…, "…")` and `case "…"`) and `syntaxes/multianim.tmLanguage.json` do not share, to keep
  the grammar in step by hand.

`install-local.ps1` rebuilds the server, bumps the patch version, builds, packages a `.vsix` and
installs it into the local VS Code profiles.

## CI

`.github/workflows/tests.yml` runs the "LSP server drift gate" (`haxe lsp/lsp-server.hxml`, then
`node vscode/drift-check.js`) and the LSP unit tests. A parser or LSP change therefore needs
`vscode/server/server.js` rebuilt (`npm run build` in `vscode/`) and committed with it. A float
constant the compiler folds (`-1.0 / 3.0`) prints differently on Windows and Linux and would fail
the gate: write such constants as literals.
