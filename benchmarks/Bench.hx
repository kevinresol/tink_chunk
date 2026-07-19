package;

import haxe.io.Bytes;
import tink.Chunk;
import tink.chunk.ChunkTools;
import why.benchkit.Runner;

using tink.chunk.ChunkTools;

class Bench {
	public static function main():Void {
		Runner.run([
			new ConstructionSuite(),
			new ConcatSuite(),
			new SliceSuite(),
			new MaterializationSuite(),
			new ByteAccessSuite(),
			new CursorSuite(),
			new ChunkToolsSuite(),
			new EqualitySuite(),
			#if nodejs
			new BufferSuite(),
			#end
		]);
	}
}

/**
	Shared fixture sizes and builders for tink_chunk benches.
	Contiguous = single ByteChunk; compound = left-folded leaves deep enough
	to hit CompoundChunk’s depth ≥ 100 flatten path when size allows.
**/
class Fixtures {
	public static inline var SIZE_64 = 64;
	public static inline var SIZE_4K = 4 * 1024;
	public static inline var SIZE_1M = 1024 * 1024;

	/** Leaf count that crosses CompoundChunk’s depth-100 flatten threshold. */
	public static inline var COMPOUND_MIN_PARTS = 128;

	public static function bytes(size:Int):Bytes {
		final b = Bytes.alloc(size);
		for (i in 0...size)
			b.set(i, i & 0xff);
		return b;
	}

	public static function contiguous(size:Int):Chunk
		return Chunk.ofBytes(bytes(size));

	/**
		Compound totaling `size` bytes from many small leaves.
		When `size` ≥ `COMPOUND_MIN_PARTS`, left-fold concat reaches the
		depth ≥ 100 flatten path in `CompoundChunk.cons`.
	**/
	public static function compound(size:Int):Chunk {
		if (size <= 0)
			return Chunk.EMPTY;

		final parts = partCount(size);
		final base = Std.int(size / parts);
		final rem = size % parts;

		var acc = Chunk.EMPTY;
		for (i in 0...parts) {
			final len = base + (i < rem ? 1 : 0);
			if (len > 0)
				acc = acc & leafBytes(len, i);
		}
		return acc;
	}

	static function partCount(size:Int):Int {
		if (size < 2)
			return size;
		return size < COMPOUND_MIN_PARTS ? size : COMPOUND_MIN_PARTS;
	}

	static function leafBytes(len:Int, salt:Int):Chunk {
		final b = Bytes.alloc(len);
		for (i in 0...len)
			b.set(i, (i + salt) & 0xff);
		return Chunk.ofBytes(b);
	}
}

/** `Chunk.ofBytes` / `ofString` for fixture sizes. */
@:name("construction")
class ConstructionSuite {
	final bytes64:Bytes;
	final bytes4k:Bytes;
	final bytes1m:Bytes;
	final str64:String;
	final str4k:String;
	final str1m:String;

	public function new() {
		bytes64 = Fixtures.bytes(Fixtures.SIZE_64);
		bytes4k = Fixtures.bytes(Fixtures.SIZE_4K);
		bytes1m = Fixtures.bytes(Fixtures.SIZE_1M);
		str64 = ascii(Fixtures.SIZE_64);
		str4k = ascii(Fixtures.SIZE_4K);
		str1m = ascii(Fixtures.SIZE_1M);
	}

	static function ascii(size:Int):String {
		final b = Bytes.alloc(size);
		for (i in 0...size)
			b.set(i, 'a'.code);
		return b.toString();
	}

	@:name("ofBytes.64")
	@:warmup(100)
	@:iterations(100000)
	public function ofBytes64():Int
		return Chunk.ofBytes(bytes64).length;

	@:name("ofBytes.4k")
	@:warmup(100)
	@:iterations(50000)
	public function ofBytes4k():Int
		return Chunk.ofBytes(bytes4k).length;

	@:name("ofBytes.1m")
	@:warmup(20)
	@:iterations(5000)
	public function ofBytes1m():Int
		return Chunk.ofBytes(bytes1m).length;

	@:name("ofString.64")
	@:warmup(100)
	@:iterations(100000)
	public function ofString64():Int
		return Chunk.ofString(str64).length;

	@:name("ofString.4k")
	@:warmup(50)
	@:iterations(10000)
	public function ofString4k():Int
		return Chunk.ofString(str4k).length;

	@:name("ofString.1m")
	@:warmup(5)
	@:iterations(200)
	public function ofString1m():Int
		return Chunk.ofString(str1m).length;
}

/**
	Many-small `concat`/`&` (tree growth through depth ≥ 100 flatten)
	and `Chunk.join` over the same leaf set.
**/
@:name("concat")
class ConcatSuite {
	final parts:Array<Chunk>;

	public function new() {
		parts = [
			for (i in 0...Fixtures.COMPOUND_MIN_PARTS)
				Fixtures.contiguous(8)
		];
	}

	@:name("manySmall")
	@:warmup(50)
	@:iterations(5000)
	public function manySmall():Int {
		var acc = Chunk.EMPTY;
		for (p in parts)
			acc = acc & p;
		return acc.length;
	}

	@:name("join")
	@:warmup(50)
	@:iterations(5000)
	public function join():Int
		return Chunk.join(parts).length;
}

#if nodejs
/** Node-only: `Chunk.ofBuffer` vs `ofBytes` at fixture sizes. */
@:name("buffer")
class BufferSuite {
	final bytes64:Bytes;
	final bytes4k:Bytes;
	final bytes1m:Bytes;
	final buf64:js.node.Buffer;
	final buf4k:js.node.Buffer;
	final buf1m:js.node.Buffer;

	public function new() {
		bytes64 = Fixtures.bytes(Fixtures.SIZE_64);
		bytes4k = Fixtures.bytes(Fixtures.SIZE_4K);
		bytes1m = Fixtures.bytes(Fixtures.SIZE_1M);
		buf64 = js.node.Buffer.hxFromBytes(bytes64);
		buf4k = js.node.Buffer.hxFromBytes(bytes4k);
		buf1m = js.node.Buffer.hxFromBytes(bytes1m);
	}

	@:name("ofBuffer.64")
	@:warmup(100)
	@:iterations(100000)
	public function ofBuffer64():Int
		return Chunk.ofBuffer(buf64).length;

	@:name("ofBytes.64")
	@:warmup(100)
	@:iterations(100000)
	public function ofBytes64():Int
		return Chunk.ofBytes(bytes64).length;

	@:name("ofBuffer.4k")
	@:warmup(100)
	@:iterations(50000)
	public function ofBuffer4k():Int
		return Chunk.ofBuffer(buf4k).length;

	@:name("ofBytes.4k")
	@:warmup(100)
	@:iterations(50000)
	public function ofBytes4k():Int
		return Chunk.ofBytes(bytes4k).length;

	@:name("ofBuffer.1m")
	@:warmup(20)
	@:iterations(5000)
	public function ofBuffer1m():Int
		return Chunk.ofBuffer(buf1m).length;

	@:name("ofBytes.1m")
	@:warmup(20)
	@:iterations(5000)
	public function ofBytes1m():Int
		return Chunk.ofBytes(bytes1m).length;
}
#end

/**
	`slice` / `sub` on contiguous vs compound (many windows, no materialize)
	and slice-then-concat (streaming carve + `&`).
**/
@:name("slice")
class SliceSuite {
	static inline var WIN = 64;

	final contig:Chunk;
	final compound:Chunk;

	public function new() {
		contig = Fixtures.contiguous(Fixtures.SIZE_4K);
		compound = Fixtures.compound(Fixtures.SIZE_4K);
	}

	@:name("contiguous.slice")
	@:warmup(50)
	@:iterations(10000)
	public function contiguousSlice():Int
		return manySlices(contig, true);

	@:name("contiguous.sub")
	@:warmup(50)
	@:iterations(10000)
	public function contiguousSub():Int
		return manySlices(contig, false);

	@:name("compound.slice")
	@:warmup(50)
	@:iterations(5000)
	public function compoundSlice():Int
		return manySlices(compound, true);

	@:name("compound.sub")
	@:warmup(50)
	@:iterations(5000)
	public function compoundSub():Int
		return manySlices(compound, false);

	@:name("sliceThenConcat")
	@:warmup(50)
	@:iterations(2000)
	public function sliceThenConcat():Int {
		var acc = Chunk.EMPTY;
		var pos = 0;
		final len = compound.length;
		while (pos < len) {
			final end = pos + WIN;
			final to = end < len ? end : len;
			acc = acc & compound.slice(pos, to);
			pos = to;
		}
		return acc.length;
	}

	/** Walk `c` in `WIN`-sized steps; `useSlice` selects `slice` vs `sub`. */
	static function manySlices(c:Chunk, useSlice:Bool):Int {
		var sum = 0;
		var pos = 0;
		final len = c.length;
		while (pos < len) {
			final end = pos + WIN;
			final to = end < len ? end : len;
			final part = useSlice ? c.slice(pos, to) : c.sub(pos, to - pos);
			sum += part.length;
			pos = to;
		}
		return sum;
	}
}

/**
	Materialize contiguous vs compound (`toBytes` / `toString` / `toHex` / `blitTo`)
	to capture flatten cost; Node-only `toBuffer`.
	`toString` uses ASCII fixtures (binary bytes can throw on some targets).
**/
@:name("materialize")
class MaterializationSuite {
	final contig:Chunk;
	final compound:Chunk;
	final contigAscii:Chunk;
	final compoundAscii:Chunk;
	final blitTarget:Bytes;

	public function new() {
		contig = Fixtures.contiguous(Fixtures.SIZE_4K);
		compound = Fixtures.compound(Fixtures.SIZE_4K);
		contigAscii = asciiContiguous(Fixtures.SIZE_4K);
		compoundAscii = asciiCompound(Fixtures.SIZE_4K);
		blitTarget = Bytes.alloc(Fixtures.SIZE_4K);
	}

	static function asciiBytes(size:Int, salt:Int = 0):Bytes {
		final b = Bytes.alloc(size);
		for (i in 0...size)
			b.set(i, 'a'.code + ((i + salt) % 26));
		return b;
	}

	static function asciiContiguous(size:Int):Chunk
		return Chunk.ofBytes(asciiBytes(size));

	/** Same shape as `Fixtures.compound`, but printable ASCII leaves. */
	static function asciiCompound(size:Int):Chunk {
		if (size <= 0)
			return Chunk.EMPTY;
		final parts = size < 2 ? size : (size < Fixtures.COMPOUND_MIN_PARTS ? size : Fixtures.COMPOUND_MIN_PARTS);
		final base = Std.int(size / parts);
		final rem = size % parts;
		var acc = Chunk.EMPTY;
		for (i in 0...parts) {
			final len = base + (i < rem ? 1 : 0);
			if (len > 0)
				acc = acc & Chunk.ofBytes(asciiBytes(len, i));
		}
		return acc;
	}

	@:name("contiguous.toBytes")
	@:warmup(50)
	@:iterations(10000)
	public function contiguousToBytes():Int
		return contig.toBytes().length;

	@:name("contiguous.toString")
	@:warmup(50)
	@:iterations(5000)
	public function contiguousToString():Int
		return contigAscii.toString().length;

	@:name("contiguous.toHex")
	@:warmup(50)
	@:iterations(2000)
	public function contiguousToHex():Int
		return contig.toHex().length;

	@:name("contiguous.blitTo")
	@:warmup(50)
	@:iterations(10000)
	public function contiguousBlitTo():Int {
		contig.blitTo(blitTarget, 0);
		return blitTarget.get(0) + blitTarget.get(blitTarget.length - 1);
	}

	@:name("compound.toBytes")
	@:warmup(50)
	@:iterations(5000)
	public function compoundToBytes():Int
		return compound.toBytes().length;

	@:name("compound.toString")
	@:warmup(50)
	@:iterations(2000)
	public function compoundToString():Int
		return compoundAscii.toString().length;

	@:name("compound.toHex")
	@:warmup(50)
	@:iterations(1000)
	public function compoundToHex():Int
		return compound.toHex().length;

	@:name("compound.blitTo")
	@:warmup(50)
	@:iterations(5000)
	public function compoundBlitTo():Int {
		compound.blitTo(blitTarget, 0);
		return blitTarget.get(0) + blitTarget.get(blitTarget.length - 1);
	}

	#if nodejs
	@:name("contiguous.toBuffer")
	@:warmup(50)
	@:iterations(10000)
	public function contiguousToBuffer():Int
		return contig.toBuffer().length;

	@:name("compound.toBuffer")
	@:warmup(50)
	@:iterations(5000)
	public function compoundToBuffer():Int
		return compound.toBuffer().length;
	#end
}

/**
	Full-length byte scans via indexed `getByte`/`[]`, `iterator()`,
	and `cursor()`+`next()` on contiguous vs compound (4 KiB).
**/
@:name("byteAccess")
class ByteAccessSuite {
	final contig:Chunk;
	final compound:Chunk;

	public function new() {
		contig = Fixtures.contiguous(Fixtures.SIZE_4K);
		compound = Fixtures.compound(Fixtures.SIZE_4K);
	}

	@:name("contiguous.getByte")
	@:warmup(50)
	@:iterations(2000)
	public function contiguousGetByte():Int
		return scanGetByte(contig);

	@:name("contiguous.arrayAccess")
	@:warmup(50)
	@:iterations(2000)
	public function contiguousArrayAccess():Int
		return scanArrayAccess(contig);

	@:name("compound.getByte")
	@:warmup(20)
	@:iterations(500)
	public function compoundGetByte():Int
		return scanGetByte(compound);

	@:name("compound.arrayAccess")
	@:warmup(20)
	@:iterations(500)
	public function compoundArrayAccess():Int
		return scanArrayAccess(compound);

	@:name("contiguous.iterator")
	@:warmup(50)
	@:iterations(2000)
	public function contiguousIterator():Int
		return scanIterator(contig);

	@:name("compound.iterator")
	@:warmup(50)
	@:iterations(1000)
	public function compoundIterator():Int
		return scanIterator(compound);

	@:name("contiguous.cursor")
	@:warmup(50)
	@:iterations(2000)
	public function contiguousCursor():Int
		return scanCursor(contig);

	@:name("compound.cursor")
	@:warmup(50)
	@:iterations(1000)
	public function compoundCursor():Int
		return scanCursor(compound);

	static function scanGetByte(c:Chunk):Int {
		var sum = 0;
		final len = c.length;
		for (i in 0...len)
			sum += c.getByte(i);
		return sum;
	}

	static function scanArrayAccess(c:Chunk):Int {
		var sum = 0;
		final len = c.length;
		for (i in 0...len)
			sum += c[i];
		return sum;
	}

	static function scanIterator(c:Chunk):Int {
		var sum = 0;
		for (b in c)
			sum += b;
		return sum;
	}

	static function scanCursor(c:Chunk):Int {
		final cur = c.cursor();
		var sum = 0;
		if (cur.length == 0)
			return 0;
		do {
			sum += cur.currentByte;
		} while (cur.next());
		return sum;
	}
}

/**
	Cursor seek / movement: `moveTo`/`moveBy` across compound leaf boundaries,
	`seek` short and long needles, and sweep/flush/prune sequences
	(patterns from CursorTest).
**/
@:name("cursor")
class CursorSuite {
	/** Exact leaf width for `Fixtures.compound(SIZE_4K)` (4096 / 128). */
	static inline var LEAF = 32;

	static inline var SHORT_NEEDLE = "\r\n";
	static inline var LONG_NEEDLE = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";

	final compound:Chunk;
	final seekShortData:Chunk;
	final seekLongData:Chunk;

	public function new() {
		compound = Fixtures.compound(Fixtures.SIZE_4K);
		seekShortData = seekFixture(SHORT_NEEDLE, 8);
		seekLongData = seekFixture(LONG_NEEDLE, 4);
	}

	/**
		Noise segments separated by `needle`, left-folded so the cursor
		sees compound part boundaries while seeking.
	**/
	static function seekFixture(needle:String, hits:Int):Chunk {
		final noiseLen = 256;
		var acc = Chunk.EMPTY;
		for (i in 0...hits) {
			acc = acc & noiseChunk(noiseLen, i) & Chunk.ofString(needle);
		}
		acc = acc & noiseChunk(noiseLen, hits);
		return acc;
	}

	static function noiseChunk(len:Int, salt:Int):Chunk {
		final b = Bytes.alloc(len);
		for (i in 0...len) {
			// Avoid CR/LF and alphabet bytes used as needles.
			b.set(i, 0x80 + ((i + salt) & 0x7f));
		}
		return Chunk.ofBytes(b);
	}

	@:name("compound.moveTo")
	@:warmup(50)
	@:iterations(5000)
	public function compoundMoveTo():Int {
		final cur = compound.cursor();
		var sum = 0;
		// Mid-leaf then next leaf start — crosses every compound boundary.
		var pos = LEAF >> 1;
		final len = compound.length;
		while (pos < len) {
			sum += cur.moveTo(pos);
			pos += LEAF;
		}
		return sum;
	}

	@:name("compound.moveBy")
	@:warmup(50)
	@:iterations(5000)
	public function compoundMoveBy():Int {
		final cur = compound.cursor();
		var sum = 0;
		// Exact leaf stride: each step lands on the next part boundary.
		while (cur.currentPos + LEAF < cur.length)
			sum += cur.moveBy(LEAF);
		return sum + cur.currentPos;
	}

	@:name("seek.shortNeedle")
	@:warmup(50)
	@:iterations(5000)
	public function seekShortNeedle():Int
		return seekAll(seekShortData, SHORT_NEEDLE);

	@:name("seek.longNeedle")
	@:warmup(50)
	@:iterations(2000)
	public function seekLongNeedle():Int
		return seekAll(seekLongData, LONG_NEEDLE);

	@:name("sweep")
	@:warmup(50)
	@:iterations(2000)
	public function sweepSeq():Int {
		final cur = compound.cursor();
		var sum = 0;
		final win = 64;
		while (cur.currentPos + win <= cur.length)
			sum += cur.sweep(win).length;
		return sum;
	}

	@:name("sweepTo")
	@:warmup(50)
	@:iterations(2000)
	public function sweepToSeq():Int {
		// CursorTest: sweep then sweepTo — carve forward by absolute positions.
		final cur = compound.cursor();
		var sum = 0;
		var target = 64;
		final len = cur.length;
		while (target < len) {
			sum += cur.sweepTo(target).length;
			target += 64;
		}
		return sum;
	}

	@:name("flush")
	@:warmup(50)
	@:iterations(2000)
	public function flushSeq():Int {
		// Streaming: advance, flush left (returns removed + prune).
		final cur = compound.cursor();
		var sum = 0;
		final step = 128;
		while (cur.length > step) {
			cur.moveTo(step);
			sum += cur.flush().length;
		}
		return sum + cur.length;
	}

	@:name("prune")
	@:warmup(50)
	@:iterations(2000)
	public function pruneSeq():Int {
		final cur = compound.cursor();
		var count = 0;
		final step = 128;
		while (cur.length > step) {
			cur.moveTo(step);
			cur.prune();
			count++;
		}
		return count + cur.length;
	}

	static function seekAll(data:Chunk, needle:String):Int {
		final cur = data.cursor();
		var sum = 0;
		while (true) {
			switch cur.seek(needle) {
				case Some(v):
					sum += v.length;
				case None:
					break;
			}
		}
		return sum + cur.length;
	}
}

/**
	ChunkTools: LE integer/double read/write loops, null-terminated strings,
	and `lpad`/`rpad` (concat growth to a target length).
**/
@:name("chunkTools")
class ChunkToolsSuite {
	/** Bytes covered per LE read stride (Double width; fits all smaller types). */
	static inline var LE_STRIDE = 8;
	/** Write-loop repetitions per bench iteration. */
	static inline var WRITE_REPS = 256;
	/** Pad from this size up to `PAD_TARGET`. */
	static inline var PAD_BASE_LEN = 16;
	static inline var PAD_TARGET = Fixtures.SIZE_4K;

	final leData:Chunk;
	final cstrings:Chunk;
	final padBase:Chunk;
	final pad:Chunk;
	final cstringOffsets:Array<Int>;

	public function new() {
		leData = Fixtures.contiguous(Fixtures.SIZE_4K);
		final built = buildCstrings(64);
		cstrings = built.chunk;
		cstringOffsets = built.offsets;
		padBase = Fixtures.contiguous(PAD_BASE_LEN);
		pad = Fixtures.contiguous(1);
	}

	/**
		`count` null-terminated ASCII payloads left-folded into one chunk;
		returns start offsets for each string.
	**/
	static function buildCstrings(count:Int):{chunk:Chunk, offsets:Array<Int>} {
		var acc = Chunk.EMPTY;
		final offsets = [];
		var pos = 0;
		for (i in 0...count) {
			offsets.push(pos);
			final payload = Chunk.ofString("payload" + i);
			acc = acc & payload & ChunkTools.writeUInt8(0);
			pos += payload.length + 1;
		}
		return {chunk: acc, offsets: offsets};
	}

	@:name("read.le")
	@:warmup(50)
	@:iterations(2000)
	public function readLe():Int {
		// Tight loop over UInt8…Int32 + Double at 8-byte strides.
		// Note: readDoubleLE currently ignores `offset` (always reads 0/4);
		// still called each stride so the API path is measured.
		var sum = 0;
		var pos = 0;
		final len = leData.length;
		while (pos + LE_STRIDE <= len) {
			sum += leData.readUInt8(pos);
			sum += leData.readInt8(pos);
			sum += leData.readUInt16LE(pos);
			sum += leData.readInt16LE(pos);
			sum += leData.readUInt24LE(pos);
			sum += leData.readInt24LE(pos);
			sum += leData.readInt32LE(pos);
			sum += Std.int(leData.readDoubleLE(pos));
			pos += LE_STRIDE;
		}
		return sum;
	}

	@:name("write.le")
	@:warmup(50)
	@:iterations(2000)
	public function writeLe():Int {
		var sum = 0;
		for (i in 0...WRITE_REPS) {
			sum += (i & 0xff).writeUInt8().length;
			// Python struct `<b` requires -128..127 (unlike silent & 0xff on other targets).
			sum += ((i & 0x7f) - 64).writeInt8().length;
			sum += i.writeUInt16LE().length;
			sum += i.writeInt16LE().length;
			sum += i.writeUInt24LE().length;
			sum += i.writeInt24LE().length;
			sum += i.writeInt32LE().length;
			sum += (i * 1.5).writeDoubleLE().length;
		}
		return sum;
	}

	@:name("readNullTerminatedString")
	@:warmup(50)
	@:iterations(5000)
	public function readNullTerminatedString():Int {
		var sum = 0;
		for (off in cstringOffsets)
			sum += cstrings.readNullTerminatedString(off).length;
		return sum;
	}

	@:name("lpad")
	@:warmup(50)
	@:iterations(2000)
	public function lpad():Int
		return padBase.lpad(pad, PAD_TARGET).length;

	@:name("rpad")
	@:warmup(50)
	@:iterations(2000)
	public function rpad():Int
		return padBase.rpad(pad, PAD_TARGET).length;
}

/**
	Chunk/Chunk and Chunk/Bytes `==` (via `toString()` in Chunk.eqChunk / reqBytes).
	ASCII fixtures: binary `toString` can throw on some targets.
	Contiguous vs compound captures flatten cost on the equality path.
**/
@:name("equality")
class EqualitySuite {
	final contigA:Chunk;
	final contigB:Chunk;
	final compoundA:Chunk;
	final compoundB:Chunk;
	final contigBytes:Bytes;
	final compoundBytes:Bytes;

	public function new() {
		final ascii = asciiBytes(Fixtures.SIZE_4K);
		contigA = Chunk.ofBytes(ascii);
		contigB = Chunk.ofBytes(ascii);
		contigBytes = ascii;
		compoundA = asciiCompound(Fixtures.SIZE_4K);
		compoundB = asciiCompound(Fixtures.SIZE_4K);
		compoundBytes = compoundA.toBytes();
	}

	static function asciiBytes(size:Int, salt:Int = 0):Bytes {
		final b = Bytes.alloc(size);
		for (i in 0...size)
			b.set(i, 'a'.code + ((i + salt) % 26));
		return b;
	}

	/** Same shape as `Fixtures.compound`, but printable ASCII leaves. */
	static function asciiCompound(size:Int):Chunk {
		if (size <= 0)
			return Chunk.EMPTY;
		final parts = size < 2 ? size : (size < Fixtures.COMPOUND_MIN_PARTS ? size : Fixtures.COMPOUND_MIN_PARTS);
		final base = Std.int(size / parts);
		final rem = size % parts;
		var acc = Chunk.EMPTY;
		for (i in 0...parts) {
			final len = base + (i < rem ? 1 : 0);
			if (len > 0)
				acc = acc & Chunk.ofBytes(asciiBytes(len, i));
		}
		return acc;
	}

	@:name("contiguous.chunk")
	@:warmup(50)
	@:iterations(5000)
	public function contiguousChunk():Int
		return (contigA == contigB ? 1 : 0) + contigA.length;

	@:name("contiguous.bytes")
	@:warmup(50)
	@:iterations(5000)
	public function contiguousBytes():Int
		return (contigA == contigBytes ? 1 : 0) + contigA.length;

	@:name("compound.chunk")
	@:warmup(50)
	@:iterations(2000)
	public function compoundChunk():Int
		return (compoundA == compoundB ? 1 : 0) + compoundA.length;

	@:name("compound.bytes")
	@:warmup(50)
	@:iterations(2000)
	public function compoundBytesEq():Int
		return (compoundA == compoundBytes ? 1 : 0) + compoundA.length;
}
