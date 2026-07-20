package tink.chunk;

import haxe.io.Bytes;
import haxe.io.BytesData;

class ByteChunk extends ChunkBase implements ChunkObject {
  //TODO: on JS this pretty much reinvents the wheel

  var data:BytesData;
  var from:Int;
  var to:Int;

  var wrapped(get, null):Bytes;
    inline function get_wrapped() {
      if (wrapped == null) {
        #if nodejs
        // View-as-data from `ofBuffer`: never `Bytes.ofData` on the Buffer itself.
        if (js.node.Buffer.isBuffer(data))
          wrapped = (cast data:js.node.Buffer).hxToBytes();
        else
        #end
          wrapped = Bytes.ofData(data);
      }
      return wrapped;
    }

  function new(data, from, to) {
    #if python
    super(); // https://github.com/HaxeFoundation/haxe/issues/7541
    #end
    this.data = data;
    this.from = from;
    this.to = to;
  }

  public inline function getByte(index:Int)
    return Bytes.fastGet(data, from + index);

  override public function flatten(into:Array<ByteChunk>)
    into.push(this);

  public inline function getLength():Int
    return to - from;

  public function getSlice(from:Int, to:Int) {
    if (to > this.getLength())
      to = this.getLength();

    if (from < 0)
      from = 0;

    return
      if (to <= from) null;
      else if (to == this.getLength() && from == 0) this;
      else {
        // Keep the same `wrapped` Bytes so JS view-backed leaves never go through
        // `Bytes.ofData` on a view-as-`getData()` object (see `of` / BytesOfView).
        var ret = new ByteChunk(data, this.from + from, to + this.from);
        ret.wrapped = this.wrapped;
        return ret;
      }
  }

  public function slice(from:Int, to:Int):Chunk
    return
      switch getSlice(from, to) {
        case null: Chunk.EMPTY;
        case v: v;
      }

  public function blitTo(target:Bytes, offset:Int):Void {
    #if nodejs
    // `ofBuffer` leaves `data` as the Node Buffer; prefer native copy over Bytes.blit.
    if (js.node.Buffer.isBuffer(data)) {
      (cast data:js.node.Buffer).copy(js.node.Buffer.hxFromBytes(target), offset, from, to);
      return;
    }
    #end
    target.blit(offset, wrapped, from, getLength());
  }

  public function toBytes():Bytes {
    #if nodejs
    if (js.node.Buffer.isBuffer(data)) {
      var copy = js.node.Buffer.allocUnsafe(to - from);
      (cast data:js.node.Buffer).copy(copy, 0, from, to);
      return copy.hxToBytes();
    }
    #end
    return wrapped.sub(from, getLength());
  }

  public function toString():String {
    #if nodejs
    if (js.node.Buffer.isBuffer(data))
      return (cast data:js.node.Buffer).toString('utf8', from, to);
    #end
    return wrapped.getString(from, getLength());
  }

  #if nodejs
  /**
    Zero-copy Buffer view over this leaf when `data` is already a Buffer / Uint8Array /
    ArrayBuffer. Does **not** go through `toBytes()` (which remains an owned copy).
  **/
  public function toBuffer():js.node.Buffer {
    if (js.node.Buffer.isBuffer(data)) {
      var buf:js.node.Buffer = cast data;
      if (from == 0 && to == buf.length)
        return buf;
      return buf.subarray(from, to);
    }
    if (js.Syntax.instanceof(data, js.lib.Uint8Array)) {
      var u8:js.lib.Uint8Array = cast data;
      return js.node.Buffer.from(u8.buffer, u8.byteOffset + from, to - from);
    }
    var ab:js.lib.ArrayBuffer = cast data;
    return js.node.Buffer.from(ab, from, to - from);
  }
  #end

  #if (js && !nodejs)
  /**
    Prefer a zero-copy `ArrayBuffer` when this leaf already spans the entire
    underlying buffer; otherwise `ArrayBuffer.slice` (unavoidable — AB has no
    offset/length view). Does not go through `toBytes()`.
  **/
  public function toArrayBuffer():js.lib.ArrayBuffer {
    if (js.Syntax.instanceof(data, js.lib.Uint8Array)) {
      var u8:js.lib.Uint8Array = cast data;
      var start = u8.byteOffset + from;
      var len = to - from;
      if (start == 0 && len == u8.buffer.byteLength)
        return u8.buffer;
      return u8.buffer.slice(start, start + len);
    }
    var ab:js.lib.ArrayBuffer = cast data;
    if (from == 0 && to == ab.byteLength)
      return ab;
    return ab.slice(from, to);
  }

  /**
    Build a Blob from a contiguous view (or AB) without an intermediate `toBytes()`
    alloc. The Blob constructor still snapshots/copies for isolation.
  **/
  public function toBlob(?opt:Dynamic):js.html.Blob {
    if (js.Syntax.instanceof(data, js.lib.Uint8Array)) {
      var u8:js.lib.Uint8Array = cast data;
      if (from == 0 && to == u8.byteLength)
        return new js.html.Blob([u8], opt);
      return new js.html.Blob([u8.subarray(from, to)], opt);
    }
    var ab:js.lib.ArrayBuffer = cast data;
    if (from == 0 && to == ab.byteLength)
      return new js.html.Blob([ab], opt);
    return new js.html.Blob([new js.lib.Uint8Array(ab, from, to - from)], opt);
  }
  #end

  /**
    Wrap `b` as a leaf chunk. Always stores `b` in `wrapped` so JS view-backed
    `Bytes` (from `tink.chunk.js.BytesOfView`) never go through `Bytes.ofData` on
    a view-as-`getData()` object. Aliases `b`'s storage; `toBytes()` still copies.
  **/
  static public function of(b:Bytes):Chunk {
    if (b.length == 0)
      return Chunk.EMPTY;
    var ret = new ByteChunk(b.getData(), 0, b.length);
    ret.wrapped = b;
    return (ret:ChunkObject);
  }

  #if nodejs
  /**
    Zero-copy wrap of a Node `Buffer` as a `ByteChunk` leaf. Stamps the Buffer for
    `Bytes.fastGet` (same annotations as `BytesOfView`) and defers the `Bytes`
    wrapper until `get_wrapped`; blit/toString/toBytes use `Buffer` when `data` is one.
  **/
  static public function ofNodeBuffer(b:js.node.Buffer):Chunk {
    if (b.length == 0)
      return Chunk.EMPTY;
    tink.chunk.js.BytesOfView.prepare(b);
    return (new ByteChunk(cast b, 0, b.length):ChunkObject);
  }
  #end

}