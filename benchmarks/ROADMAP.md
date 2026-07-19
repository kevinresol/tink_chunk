# tink_chunk Benchmark Suite Roadmap

Roadmap for benchmarking **tink_chunk** with **why-benchkit** (already wired via [`bench.hxml`](../bench.hxml) and [`haxe_libraries/why-benchkit.hxml`](../haxe_libraries/why-benchkit.hxml)).

This suite must **not** reimplement timing, reporting, or multi-target orchestration.

## Goals

- Measure hot paths that justify the zero-copy design (concat / slice vs materialization).
- Produce results **per supported Haxe target** via why-benchkit’s host runner.
- Always print a console summary; optionally emit JSON through the CLI (`--json` / `--json-dir`).
- Gate Node-only Buffer benches behind `#if nodejs` (compiled only on the `node` target).

## Dependency

- **why-benchkit** (lix path dep)
- this repo’s [`src/`](../src/) (tink_chunk), via `-cp src` in `bench.hxml` (add when implementing)

## Supported targets

why-benchkit host names aligned with CI ([`.github/workflows/ci.yml`](../.github/workflows/ci.yml)):

`interp`, `neko`, `python`, `node`, `lua`, `cpp`, `jvm`

(`js` exists in why-benchkit but is out of the default matrix for this suite.)

## Run

```bash
lix run why-benchkit run --targets interp,neko,python,node,lua,cpp,jvm --json-dir=bench-out
```

Single-target example:

```bash
lix run why-benchkit run --targets node --json-dir=bench-out
```

## Agent workflow

Each **chunk** below is one implement pass + one review pass (separate agents).

Work **one chunk at a time**. Use that chunk’s checklist and log only; leave other chunks untouched.

### Impl instructions

- Put suites in [`Bench.hx`](Bench.hx); register with `Runner.run([new Suite(), …])` (array literal required).
- Use `@:name`, `@:warmup`, `@:iterations` on suite classes / methods.
- **Return a value** from every bench body so DCE cannot erase work.
- Gate `ofBuffer` / `toBuffer` with `#if nodejs`.
- Do not reimplement timing or reporters.
- Ensure `bench.hxml` includes `-cp src` (and any needed libs) so Chunk compiles.
- Check off impl items in the chunk checklist; append a line to that chunk’s **Agent log**.

### Review instructions

- Confirm ops match the chunk ops list; fixtures cover contiguous vs compound where required.
- Confirm returns are non-trivial; metadata present; Node gates correct.
- Confirm no framework reimplementation; `bench.hxml` classpath still includes `src/` + why-benchkit.
- Check off review items in the chunk checklist; append a line to that chunk’s **Agent log**.

### Progress overview

| Chunk | Focus | Status |
|-------|--------|--------|
| **0** | Fixtures + entry | ☑ |
| **1** | Construction / concat | ☑ |
| **2** | Slice / zero-copy | ☑ |
| **3** | Materialization | ☑ |
| **4** | Byte access | ☑ |
| **5** | Cursor / seek | ☑ |
| **6** | ChunkTools | ☑ |
| **7** | Equality | ☑ |
| **8** | Docs / verify | ☑ |

Mark a chunk **done** (☑) only after both impl and review checklists are complete.

**Later (not agent chunks yet):** optional CI job uploading JSON; optional baseline vs raw `haxe.io.Bytes`.

---

## Chunk 0 — Fixtures + entry

**Deliverable:** Shared fixture helpers (64 B / 4 KiB / 1 MiB; contiguous vs deep compound); `Runner.run([...])` shell; remove placeholders.

### Ops

- Fixture helpers for fixed sizes: 64 B, 4 KiB, 1 MiB
- Contiguous vs deep compound fixtures (depth ≥ 100 flatten path in [`CompoundChunk.hx`](../src/tink/chunk/CompoundChunk.hx) where relevant)
- `Runner.run([…])` entry shell in [`Bench.hx`](Bench.hx); remove placeholders
- Ensure `bench.hxml` has `-cp src` so Chunk compiles

### Checklist

**Impl**
- [x] Fixture helpers added (sizes + contiguous / compound)
- [x] `Runner.run([...])` shell in place; placeholders removed
- [x] `bench.hxml` includes `-cp src` (+ needed libs)

**Review**
- [x] Fixtures usable by later chunks; compound depth adequate
- [x] Entry compiles / runs on at least one target
- [x] No timing/reporter reimplementation

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | Fixtures (64/4K/1M, contiguous + compound≥128 leaves); Runner.run([]); -cp src; placeholders removed |
| 2026-07-19 | review | review | Passed: sizes/contiguous/compound OK; flatten hit for ≥128 parts (ends depth~29); Runner.run([]) smoke on interp; bench.hxml -cp src + why-benchkit; no framework reimpl |

---

## Chunk 1 — Construction / concat

**Deliverable:** `ofBytes` / `ofString`; many-small `concat`/`&`; `join`; `#if nodejs` `ofBuffer`.

### Ops

- `Chunk.ofBytes` / `ofString` for fixed sizes (64 B, 4 KiB, 1 MiB)
- Repeated `concat` / `&` of many small chunks (tree growth; depth ≥ 100 flatten in [`CompoundChunk.hx`](../src/tink/chunk/CompoundChunk.hx))
- `Chunk.join` over N chunks
- **Node-only:** `Chunk.ofBuffer` vs `ofBytes`

### Checklist

**Impl**
- [x] `ofBytes` / `ofString` benches for fixture sizes
- [x] Many-small `concat` / `&` bench
- [x] `join` bench
- [x] `#if nodejs` `ofBuffer` bench
- [x] Suites registered; every body returns a value

**Review**
- [x] Ops match list; contiguous vs compound covered where needed
- [x] Returns non-trivial; metadata present; Node gate correct
- [x] No framework reimplementation; classpath OK

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | ConstructionSuite (ofBytes/ofString 64/4k/1m); ConcatSuite (manySmall `&` + join, 128×8B leaves); BufferSuite `#if nodejs` ofBuffer vs ofBytes; registered in Runner.run; all bodies return length |
| 2026-07-19 | review | review | Passed: ops match (ofBytes/ofString sizes; manySmall `&`≡concat + join @128 leaves; node ofBuffer vs ofBytes); compound built by concat (flatten path); returns `.length`; @:name/@:warmup/@:iterations; BufferSuite `#if nodejs`; Runner only; bench.hxml -cp src + why-benchkit; smoke interp+node OK |

---

## Chunk 2 — Slice / zero-copy

**Deliverable:** `slice`/`sub` contiguous vs compound; slice-then-concat.

### Ops

- `slice` / `sub` on contiguous vs compound (many slices, no materialize)
- Slice-then-concat patterns (typical streaming use)

### Checklist

**Impl**
- [x] Contiguous `slice` / `sub` benches
- [x] Compound `slice` / `sub` benches
- [x] Slice-then-concat benches
- [x] Suites registered; every body returns a value

**Review**
- [x] Ops match list; contiguous vs compound covered
- [x] Returns non-trivial; metadata present
- [x] No framework reimplementation; classpath OK

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | SliceSuite: contiguous/compound `slice`+`sub` (4K, 64B windows, length sum); sliceThenConcat on compound (`&`); registered; smoke interp OK |
| 2026-07-19 | review | review | Passed: ops match (contig/compound slice+sub; sliceThenConcat on compound); returns length sums; @:name/@:warmup/@:iterations; no Node ops; Runner only; bench.hxml -cp src + why-benchkit; smoke interp OK. Note: 4K only (ops OK); `sub`≡`slice` alias |

---

## Chunk 3 — Materialization

**Deliverable:** `toBytes` / `toString` / `toHex` / `blitTo` contiguous vs compound; `#if nodejs` `toBuffer`.

### Ops

- `toBytes`, `toString`, `toHex`, `blitTo` on contiguous vs compound (flatten cost)
- **Node-only:** `toBuffer`

### Checklist

**Impl**
- [x] Contiguous materialization benches (`toBytes` / `toString` / `toHex` / `blitTo`)
- [x] Compound materialization benches (same ops)
- [x] `#if nodejs` `toBuffer` bench
- [x] Suites registered; every body returns a value

**Review**
- [x] Ops match list; contiguous vs compound covered
- [x] Returns non-trivial; metadata present; Node gate correct
- [x] No framework reimplementation; classpath OK

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | MaterializationSuite: contig/compound toBytes/toHex/blitTo (4K binary); toString on ASCII contig/compound (binary throws Invalid string on interp); `#if nodejs` toBuffer contig+compound; registered; returns length or blit sample bytes; smoke interp+node OK |
| 2026-07-19 | review | review | Passed: ops match (contig/compound toBytes/toString/toHex/blitTo; `#if nodejs` toBuffer both shapes); 4K fixtures (compound 128 leaves); returns `.length` or blit sample bytes; @:name/@:warmup/@:iterations; toString ASCII justified; Runner only; bench.hxml -cp src + why-benchkit; smoke interp+node OK (toBuffer only on node) |

---

## Chunk 4 — Byte access

**Deliverable:** `getByte`/`[]`, `iterator()`, `cursor()`+`next()` full scans.

### Ops

- Indexed `getByte` / `[]` over full length
- `iterator()` full scan
- `cursor()` + `next()` full scan

### Checklist

**Impl**
- [x] Indexed `getByte` / `[]` full-scan benches
- [x] `iterator()` full-scan bench
- [x] `cursor()` + `next()` full-scan bench
- [x] Suites registered; every body returns a value

**Review**
- [x] Ops match list; fixtures cover contiguous vs compound where required
- [x] Returns non-trivial; metadata present
- [x] No framework reimplementation; classpath OK

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | ByteAccessSuite: contig/compound getByte+[]/iterator/cursor+next full scans (4K); registered; returns byte sums; smoke interp OK |
| 2026-07-19 | review | review | Passed: ops match (contig/compound getByte+[]/iterator/cursor+next full scans @4K); returns byte sums; @:name/@:warmup/@:iterations; no Node ops; Runner only; bench.hxml -cp src + why-benchkit; smoke interp OK. Note: `[]`≡`getByte` same method (near-identical timings); compound indexed ~50× slower |

---

## Chunk 5 — Cursor / seek

**Deliverable:** `moveTo`/`moveBy`; `seek` short/long needles; sweep/flush/prune sequences.

### Ops

- `moveTo` / `moveBy` across compound boundaries
- `seek` for a delimiter (short and long needles) via [`Seekable`](../src/tink/chunk/Seekable.hx)
- `sweep` / `sweepTo` / `flush` / `prune` — representative sequences from [`CursorTest.hx`](../tests/CursorTest.hx)

### Checklist

**Impl**
- [x] `moveTo` / `moveBy` benches across compound boundaries
- [x] `seek` short-needle and long-needle benches
- [x] `sweep` / `sweepTo` / `flush` / `prune` sequence benches
- [x] Suites registered; every body returns a value

**Review**
- [x] Ops match list; sequences reflect CursorTest patterns
- [x] Returns non-trivial; metadata present
- [x] No framework reimplementation; classpath OK

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | CursorSuite: compound moveTo/moveBy (4K, 32B leaf stride across 128 parts); seek.shortNeedle (`\r\n`×8) + seek.longNeedle (52-char alphabet×4); sweep/sweepTo/flush/prune sequences on compound; registered; returns pos sums / seek lengths / swept lengths / prune counts; smoke interp OK |
| 2026-07-19 | review | review | Passed: ops match (compound moveTo/moveBy @32B leaf; seek short `\r\n` + long alphabet via Seekable; sweep/sweepTo/flush/prune on compound); CursorTest-style sweep then sweepTo; returns pos/length/count sums; @:name/@:warmup/@:iterations; no Node ops; Runner only; bench.hxml -cp src + why-benchkit; smoke interp OK. Note: sweep/sweepTo slow (~227 ops/s) via right().slice — expected |

---

## Chunk 6 — ChunkTools

**Deliverable:** LE read/write loop; `readNullTerminatedString`; `lpad`/`rpad`.

### Ops

From [`ChunkTools.hx`](../src/tink/chunk/ChunkTools.hx):

- Read/write LE integers in a tight loop (`UInt8` … `Int32`, `Double`)
- `readNullTerminatedString`
- `lpad` / `rpad`

### Checklist

**Impl**
- [x] LE read/write loop benches
- [x] `readNullTerminatedString` bench
- [x] `lpad` / `rpad` benches
- [x] Suites registered; every body returns a value

**Review**
- [x] Ops match list
- [x] Returns non-trivial; metadata present
- [x] No framework reimplementation; classpath OK

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | ChunkToolsSuite: read.le (UInt8…Int32+Double @8B strides on 4K contig) + write.le (256× all writers); readNullTerminatedString (64 C-strings); lpad/rpad (16→4K, 1B pad); registered; returns sums/lengths; smoke interp OK. Note: readDoubleLE ignores offset (always 0/4) — still called each stride |
| 2026-07-19 | review | review | Passed: ops match (read/write LE UInt8…Int32+Double; readNullTerminatedString×64; lpad/rpad 16→4K); returns sums/lengths; @:name/@:warmup/@:iterations; no Node ops; Runner only; bench.hxml -cp src + why-benchkit; smoke interp OK. Notes: readDoubleLE ignores offset (library quirk, still invoked each stride); rpad ≪ lpad on interp (~44 vs ~333 ops/s) via right-fold compound growth |

---

## Chunk 7 — Equality

**Deliverable:** Chunk/Chunk and Chunk/Bytes `==`.

### Ops

- `==` Chunk/Chunk and Chunk/Bytes (currently goes through `toString()` in [`Chunk.hx`](../src/tink/Chunk.hx))

### Checklist

**Impl**
- [x] Chunk/Chunk `==` bench
- [x] Chunk/Bytes `==` bench
- [x] Suites registered; every body returns a value

**Review**
- [x] Ops match list
- [x] Returns non-trivial; metadata present
- [x] No framework reimplementation; classpath OK

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | EqualitySuite: contig/compound Chunk/Chunk + Chunk/Bytes `==` (4K ASCII; binary toString throws); returns eq?1:0 + length; registered; smoke interp OK. Note: compound.bytes ≫ compound.chunk (~30k vs ~17k ops/s) — Bytes already flat, second toString cheaper |
| 2026-07-19 | review | review | Passed: ops match (Chunk/Chunk + Chunk/Bytes `==` via eqChunk/reqBytes→toString); contig+compound @4K ASCII justified; returns `(eq?1:0)+length`; @:name/@:warmup/@:iterations; no Node ops; Runner only; bench.hxml -cp src + why-benchkit; smoke interp OK. Note: ascii helpers duplicated vs MaterializationSuite (non-blocking) |

---

## Chunk 8 — Docs / verify

**Deliverable:** Execute matrix; note console + `bench-out/` layout in agent log.

### Ops

- Run full matrix (see **Run** above)
- Confirm console summary shape (sketch below)
- Record `bench-out/` layout / paths in this chunk’s log

### Checklist

**Impl**
- [x] Full matrix executed (`interp`, `neko`, `python`, `node`, `lua`, `cpp`, `jvm`)
- [x] Console summary verified
- [x] JSON under `bench-out/` noted in log

**Review**
- [x] All prior chunks marked done in progress overview
- [x] Log notes console + `bench-out/` layout clearly
- [x] No unexpected failures / missing targets

### Agent log

| When | Agent | Role (impl/review) | Notes |
|------|-------|--------------------|-------|
| 2026-07-19 | impl | impl | Full matrix OK (interp/neko/python/node/lua/cpp/jvm). Console: `benchmark  (<platform>, haxe <ver>)` + `suite: <name>` + `  <bench>  <ops> ops/sec  (<ms> ms, <n> iter, <w> warmup)` (matches ConsoleReporter; sketch updated). JSON (dirty tree): `bench-out/_dirty/4.3.7/{interp,neko,python,node,lua,cpp,jvm}.json` + `_dirty/manifest.json` (`files`+`timestamp`); root `bench-out/manifest.json` lists clean SHAs only (earlier clean partial: `81dccd…/4.3.7/{interp,neko,lua}.json`). README Benchmarks section added. Fixes for matrix: `write.le` clamp int8 to [-64,63] (Python `struct '<b'`); bump `hxcpp` 4.1.15→4.3.2 (4.1.15: “Hxcpp is out of date”). Lua needed Lua 5.4 + luarocks deps (default brew Lua 5.5 breaks haxe-deps). Note: cpp can print negative ops/sec on sub-ms timings; node JSON `target` field is `js`. |
| 2026-07-19 | review | review | Passed: chunks 0–7 already ☑; README Benchmarks + Run cmd + dirty/clean `bench-out/` layout accurate; console sketch matches ConsoleReporter / matrix-full.log; all 7 targets present (`_dirty/4.3.7/*.json`, 8 suites/46 benches; node 9/54 w/ buffer); no failures; Runner-only (no timing/reporter reimpl); `bench.hxml` `-cp src` + why-benchkit; `write.le` int8 clamp + hxcpp 4.3.2 OK. Non-blocking: cpp negative ops/sec (timer); JSON `target` uses Haxe names (`eval`/`js`/`java`); Lua needs 5.4. Entire ROADMAP complete. |

---

## Console summary sketch

Actual `ConsoleReporter` shape (why-benchkit); host also prints `why-benchkit: target <name>` before each travix run:

```
benchmark  (js, haxe 4.3.7)
suite: concat
  manySmall  4284.2 ops/sec  (46.683 ms, 200 iter, 20 warmup)
  join       4216.83 ops/sec  (47.429 ms, 200 iter, 20 warmup)
suite: slice
  contiguous.slice  ...
  compound.slice    ...
suite: materialize
  contiguous.blitTo  ...
  compound.blitTo    ...
suite: cursor
  seek.shortNeedle  ...
  ...
```

JSON path (when `--json-dir=bench-out`): clean tree → `bench-out/<full-sha>/<haxe>/<target>.json` plus folder + root `manifest.json`; dirty → `bench-out/_dirty/…` (not listed in root catalog).

## Out of scope for suite v1

- Implementing why-benchkit inside this repo.
- Browser-only APIs (`Uint8Array` / `Blob`) unless a js browser runner is added later.
- CI artifact upload and raw `Bytes` baseline (later).
