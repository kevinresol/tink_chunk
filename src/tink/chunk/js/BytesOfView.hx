package tink.chunk.js;

#if js
import haxe.io.Bytes;
import js.lib.Uint8Array;

/**
	Zero-copy bridge from a `Uint8Array` view to `haxe.io.Bytes`, same technique as
	hxnodejs `Helper.bytesOfBuffer` / `Buffer.hxToBytes`.

	Haxe JS stdlib pins `hxBytes` / `bytes` on the **ArrayBuffer**. This helper pins on
	the **view** instead — required for partial views over a shared pool AB (stamping the
	AB would contend across views). Use only when the view does not span the entire AB;
	full-span views can use `Bytes.ofData(view.buffer)`.

	Caveats:
	- Depends on private JS `Bytes` layout (same bet hxnodejs already makes).
	- Hacked `Bytes.getData()` returns the view, not the pool `ArrayBuffer`.
**/
class BytesOfView {
	/**
		Build `Bytes` that alias `view` without copying (view-pinned). Caller mutations are
		visible through the returned `Bytes` and vice versa. Works for Node `Buffer` too
		(`Buffer` is a `Uint8Array`).
	**/
	static public function u8arrayToBytes(view:Uint8Array):Bytes untyped {
		var o = Object.create(haxe.io.Bytes.prototype);
		// Basically the haxe.io.Bytes constructor, but keeping the given view
		// instead of `new Uint8Array(data)` over the full underlying buffer.
		o.length = view.byteLength;
		o.b = view;
		view.bufferValue = view;
		view.hxBytes = o;
		view.bytes = view;
		return o;
	}
}
#end
