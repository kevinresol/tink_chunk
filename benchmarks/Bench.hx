package;

import haxe.io.Bytes;
import tink.Chunk;
import why.benchkit.Runner;

class Bench {
	public static function main():Void {
		Runner.run([
			new ConstructionSuite(),
			new ConcatSuite(),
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
