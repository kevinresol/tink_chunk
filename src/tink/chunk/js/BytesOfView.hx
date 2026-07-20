package tink.chunk.js;

#if js
import haxe.io.Bytes;
import js.lib.Uint8Array;

/**
  Zero-copy bridge from a `Uint8Array` view to `haxe.io.Bytes`, same technique as
  hxnodejs `Helper.bytesOfBuffer`.

  Annotations (`bufferValue`, `hxBytes`, `bytes`) are stamped on the **view**, not the
  shared `ArrayBuffer` — pool slabs and subviews share one AB; stamping the AB would
  contend across views.

  Caveats:
  - Depends on private JS `Bytes` layout (same bet hxnodejs already makes).
  - Hacked `Bytes.getData()` returns the view (or Buffer), not the pool `ArrayBuffer`.
  - Always pass the result through `ByteChunk.of` so `wrapped` is set and
    `get_wrapped` never calls `Bytes.ofData` on a view-as-data object.
**/
class BytesOfView {
  /**
    Build `Bytes` that alias `view` without copying. Caller mutations are visible
    through the returned `Bytes` and vice versa.
  **/
  static public function of(view:Uint8Array):Bytes untyped {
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
