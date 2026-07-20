package tink.chunk;

import haxe.io.Bytes;
import haxe.io.BytesData;

class ByteChunk extends ChunkBase implements ChunkObject {

  #if js
  var view:js.lib.Uint8Array;
  #end
  var data:BytesData;
  var from:Int;
  var to:Int;

  var wrapped(get, null):Bytes;
    inline function get_wrapped() {
      if (wrapped == null) {
        #if js
        // Full-span view: stdlib AB-pinned path. Partial view: hxnodejs-style view pin.
        if (view.byteOffset == 0 && view.byteLength == view.buffer.byteLength)
          wrapped = Bytes.ofData(view.buffer);
        else
          wrapped = tink.chunk.js.BytesOfView.u8arrayToBytes(view);
        #else
        wrapped = Bytes.ofData(data);
        #end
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
    #if js
    return view[from + index];
    #else
    return Bytes.fastGet(data, from + index);
    #end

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
        var ret = new ByteChunk(data, this.from + from, to + this.from);
        ret.wrapped = this.wrapped;
        #if js
        ret.view = this.view;
        #end
        return ret;
      }
  }

  public function slice(from:Int, to:Int):Chunk
    return
      switch getSlice(from, to) {
        case null: Chunk.EMPTY;
        case v: v;
      }

  public function blitTo(target:Bytes, offset:Int):Void
    target.blit(offset, wrapped, from, getLength());

  public function toBytes():Bytes
    return wrapped.sub(from, getLength());

  public function toString():String
    return wrapped.getString(from, getLength());

  #if nodejs
  /**
    Zero-copy Buffer view over this leaf's `view` range.
    Does **not** go through `toBytes()` (which remains an owned copy).
  **/
  public function toBuffer():js.node.Buffer
    return js.node.Buffer.from(view.buffer, view.byteOffset + from, to - from);
  #end

  #if (js && !nodejs)
  /**
    Prefer a zero-copy `ArrayBuffer` when this leaf already spans the entire
    underlying buffer; otherwise `ArrayBuffer.slice` (unavoidable — AB has no
    offset/length view). Does not go through `toBytes()`.
  **/
  public function toArrayBuffer():js.lib.ArrayBuffer {
    var start = view.byteOffset + from;
    var len = to - from;
    if (start == 0 && len == view.buffer.byteLength)
      return view.buffer;
    return view.buffer.slice(start, start + len);
  }

  /**
    Build a Blob from a contiguous view without an intermediate `toBytes()`
    alloc. The Blob constructor still snapshots/copies for isolation.
  **/
  public function toBlob(?opt:Dynamic):js.html.Blob {
    if (from == 0 && to == view.byteLength)
      return new js.html.Blob([view], opt);
    return new js.html.Blob([view.subarray(from, to)], opt);
  }
  #end

  /**
    Wrap `b` as a leaf chunk. Always stores `b` in `wrapped`.
    Aliases `b`'s storage; `toBytes()` still copies.
  **/
  static public function of(b:Bytes):Chunk {
    if (b.length == 0)
      return Chunk.EMPTY;
    #if js
    var v = @:privateAccess b.b;
    var ret = new ByteChunk(v.buffer, 0, b.length);
    ret.view = v;
    #else
    var ret = new ByteChunk(b.getData(), 0, b.length);
    #end
    ret.wrapped = b;
    return (ret:ChunkObject);
  }

  #if js
  /**
    Zero-copy wrap of a `Uint8Array` (including Node `Buffer`) as a leaf.
    Stores `view` and defers `Bytes` until needed; `toBytes()` still copies.
  **/
  static public function ofUint8Array(b:js.lib.Uint8Array):Chunk {
    if (b.byteLength == 0)
      return Chunk.EMPTY;
    var ret = new ByteChunk(b.buffer, 0, b.byteLength);
    ret.view = b;
    return (ret:ChunkObject);
  }
  #end
}
