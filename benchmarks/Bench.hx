package;

import haxe.io.Bytes;
import tink.Chunk;
import why.benchkit.Runner;

class Bench {
	public static function main():Void {
		Runner.run([
			// Suites registered in later chunks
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
