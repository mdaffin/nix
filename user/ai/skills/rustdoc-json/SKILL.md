---
name: rustdoc-json
description: |
  Query the exact API of any Rust crate from rustdoc JSON maps (`target/doc/<crate>.json`):
  exact signatures, methods, struct fields, enum variants — version-pinned, offline, in any repo.
  Covers finding/generating the maps (nightly `cargo doc -Zunstable-options --output-format json`)
  and the jq recipes to query them.
---

# rustdoc-json

rustdoc JSON is a machine-readable dump of a crate's **entire public API**: every
item with its exact type signatures, doc comments, and source spans — for the
**exact version that was compiled** (per `Cargo.lock`), not "latest". When the
question is "what does this dependency actually expose, and what's the precise
signature?", this beats docs.rs, whose `latest` may be a different minor version.

## 1. Find (or make) the map

1. **Look for existing files** — they are usually generated next to build output,
   e.g. `target/doc/<crate>.json` (one per crate). In this repo: 45 files under
   `target/doc/`, covering the whole dependency graph plus the workspace crate
   (`gitkeeper.json`).
2. **Verify a candidate** — any JSON file with these three top-level keys is a
   rustdoc JSON map:

   ```sh
   jq -e 'has("format_version") and has("index") and has("paths")' FILE
   ```

3. **If none exist, generate one.** This is an unstable (nightly) feature — any
   nightly `cargo` works:
   - This repo: `cargo-nightly doc -Zunstable-options --output-format json`.
     `cargo-nightly` is provided by `flake.nix` (a wrapper script that execs the
     Nix `rust-bin.nightly` `cargo`), so run it inside the dev shell
     (`nix develop` / `devenv up`). There is **no rustup** in this environment —
     `cargo +nightly` will not work.
   - Elsewhere: use whatever supplies a nightly toolchain (Nix `rust-bin.nightly`,
     or `rustup toolchain install nightly` + `cargo +nightly` if rustup exists).
   A single run at the workspace root emits **one file per crate in the
   dependency graph** (observed: 45 crates including transitive dependencies,
   in a few seconds), written to `target/doc/`.
4. Files under `target/` disappear with `cargo clean`. Regenerate, or fall back
   to docs.rs while noting the version may differ from `Cargo.lock`.

## 2. Rules of thumb

- Files are several MB, single line. **Never read or `cat` them whole — query with `jq` only.**
- Every entry has a `crate_id`: `0` is the documented crate; other ids index into
  `external_crates` (id → `{name, path}` to its `.rmeta`). `paths` and `index`
  therefore also contain referenced external items (std, core, ...) — filter with
  `crate_id == 0` to stay in-crate.

## 3. Schema (verified against `format_version: 61`)

- `root` — item id of the crate root. `index` — map **string id → item** covering
  *every* item (types **and all methods**; ~8.1k entries for git2 0.21).
- `paths` — map **string id → `{crate_id, path, kind}`**, e.g.
  `git2::repo::Repository::author_from_env`. **Gotcha: it only covers top-level
  items** — structs, enums, variants, free functions, associated functions,
  constants. **`self` methods are NOT in `paths`** (`Remote::name_bytes` exists
  only in `index`). Use `index` for methods.
- Item shape: `{id, crate_id, name, span: {filename, begin, end}, visibility,
  docs, inner: <kind>}`. Kinds: `struct`, `enum`, `function`, `impl`, `trait`,
  `module`, `variant`, `struct_field`, `assoc_const`, `assoc_type`, `constant`,
  `type_alias`, `use` (no trailing underscores).
- Cross-references hold **numeric ids** (`impl.items`, `struct.kind.plain.fields`,
  `enum.variants`) while `index` keys are **strings** → always look them up with
  `$i[($id|tostring)]`.
- Types are lazy graphs: `resolved_path: {path: "Option", args: {...}}`, or a
  qualified name like `"crate::IndexTime"`; primitive fields have `path: null`.
- `function` items: `inner.function.sig.inputs` is `[[name, type-graph], ...]`,
  `inner.function.sig.output` the return type. `impl` items:
  `inner.impl.for.resolved_path.path` is the **simple name** of the impl target;
  `inner.impl.items` lists its methods/consts.
- Method names collide across types (git2 has nine `name_bytes`) → disambiguate
  with `span.filename` (the module source file, e.g. `endswith("remote.rs")`).

## 4. jq recipes

Pick the crate file: `F=target/doc/<crate>.json`. The recipes below use `git2`
and its `Remote` type as the running example — swap in any crate/type.

**Public types of a crate** (from `paths`):

```sh
jq -r '.paths | to_entries[] | select(.value.crate_id==0 and .value.kind=="struct") | .value.path|join("::")' $F
```

**All public methods of a type** (impl scan through `index`):

```sh
jq -r '
  .index as $i
  | [ $i[] | select(.inner.impl != null)
        | select(.inner.impl.for.resolved_path.path == "Remote" and (.inner.impl.items|length)>0) ][]
  | .inner.impl.items[] as $id
  | $i[($id|tostring)] as $m
  | select($m.visibility == "public")
  | $m.name' $F
```

**One method — name, docs, exact signature** (disambiguate by source file):

```sh
jq -r '
  .index | to_entries[]
  | select(.value.name=="name_bytes" and (.value.span.filename|endswith("remote.rs")))
  | "id=\(.key) vis=\(.value.visibility)
docs=\(.value.docs)
inputs=\(.value.inner.function.sig.inputs|tojson)
output=\(.value.inner.function.sig.output|tojson)"' $F
```

**Fields of a struct** (field type = `inner.struct_field.resolved_path`):

```sh
jq -r '
  .index as $i
  | [.index[] | select(.name=="IndexEntry" and .inner.struct != null)][]
  | .inner.struct.kind.plain.fields[] as $id
  | $i[($id|tostring)]
  | "\(.name): \(.inner.struct_field.resolved_path.path // "primitive")"' $F
```

**Variants of an enum**:

```sh
jq -r '
  .index as $i
  | [.index[] | select(.name=="BranchType" and .inner.enum != null)][]
  | .inner.enum.variants[] as $id
  | $i[($id|tostring)].name' $F
```

**Which item(s) own a name** (find all types defining e.g. `open`, then pick by span):

```sh
jq -r '.index | to_entries[] | select(.value.name=="open") | "\(.key)  \(.value.span.filename)"' $F
```

## 5. Tips

- `span.filename` points into the real source: registry crates under
  `~/.cargo/registry/src/.../<crate>-<version>/src/<module>.rs`, workspace crates
  under the repo. Open it for trait bounds or implementation details when the
  signature alone is ambiguous.
- The workspace's own crate gets its own map too (here: `gitkeeper.json`) — same
  recipes apply to your project's public API.
- Structs with private internals (git2's `Index`, `FetchOptions`) show
  `has_stripped_fields: true` with no public fields — their entire API is in the
  `impl` blocks, which is exactly what the "methods of a type" recipe returns.
