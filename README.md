# Tinkerbell Binary Chunks

[![Build Status](https://github.com/haxetink/tink_chunk/actions/workflows/ci.yml/badge.svg)](https://github.com/haxetink/tink_chunk/actions)
[![Gitter](https://badges.gitter.im/Join%20Chat.svg)](https://gitter.im/haxetink/public)

This library provides an abstraction for readonly binary data, that can be sliced and concatenated without copying the actual payload.

```haxe
abstract Chunk {

  var length(get, never):Int;
  function concat(that:Chunk):Chunk;

  function cursor():ChunkCursor;//see below
  function iterator():Iterator;

  function slice(from:Int, to:Int):Chunk;
  function blitTo(target:Bytes, offset:Int):Void;

  static var EMPTY(default, null):Chunk;

  //Some implicit conversions:

  @:to function toString():String;
  @:to function toBytes():Bytes;

  @:from static private function ofBytes(b:Bytes):Chunk;
  @:from static private function ofString(s:String):Chunk;

  //A few defitions for `&` to concatenate with other chunks but also strings and bytes

  @:op(a & b) static private function catChunk(a:Chunk, b:Chunk):Chunk;
  @:op(a & b) static private function rcatString(a:Chunk, b:String):Chunk;
  @:op(a & b) static private function lcatString(a:String, b:Chunk):Chunk;
  @:op(a & b) static private function lcatBytes(a:Bytes, b:Chunk):Chunk;
  @:op(a & b) static private function rcatBytes(a:Chunk, b:Bytes):Chunk;
}

class ChunkCursor {
  var length(default, null):Int;
  var currentPos(default, null):Int;
  var currentByte(default, null):Int;
  function next():Bool;
}
```

The cursor is not unlike a normal iterator. It's API will however be expanded for seeking and other niceties. To iterate over just a part of a chunk just grab the `slice` you need first and then create a cursor or iterator.

## JS typed arrays / Node Buffer

On browser JS, `Chunk.ofUint8Array` and `Chunk.ofDataView` wrap the view as a `ByteChunk` **without copying** (same aliasing model as `ofBytes`: mutations to the underlying buffer are visible through the chunk and vice versa). Older versions isolated via `ArrayBuffer.slice`; call `toBytes()` when you need an owned copy.

On Node, `Chunk.ofBuffer` uses the same zero-copy path (`Buffer` is a `Uint8Array`). There is no separate `BufferChunk` type.

Implementation notes (JS / Node): `ByteChunk` stores a `Uint8Array` `view` and indexes it with `from`/`to`. A `haxe.io.Bytes` wrapper is created only when needed: full-span views use `Bytes.ofData` (stdlib AB pinning); partial views use the hxnodejs-style view-pin hack (`BytesOfView.u8arrayToBytes`).

## Benchmarks

Hot-path benches live in [`benchmarks/`](benchmarks/) and run through [why-benchkit](https://github.com/kevinresol/why-benchkit) (see [`bench.hxml`](bench.hxml)). Full matrix and suite roadmap: [`benchmarks/ROADMAP.md`](benchmarks/ROADMAP.md).

```bash
lix run why-benchkit run --targets interp,neko,python,node,jvm --json-dir=bench-out
```

Console always prints a per-suite summary. With `--json-dir`, results land under `bench-out/<git-sha>/<haxe>/<target>.json` when the tree is clean, or `bench-out/_dirty/…` when dirty (`bench-out/` is gitignored).
