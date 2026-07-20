package tink;

import haxe.io.Bytes;
import haxe.io.BytesData;
import tink.chunk.*;

private class EmptyChunk extends ChunkBase implements ChunkObject {
  public function new() {
    #if python
    super(); // https://github.com/HaxeFoundation/haxe/issues/7541
    #end
  }
  
  public function getByte(i:Int)
    return 0;
    
  public function getLength()
    return 0;
    
  public function slice(from:Int, to:Int):Chunk
    return this;
    
  public function blitTo(target:Bytes, offset:Int):Void {}
    
  public function toString()
    return '';
    
  public function toBytes()
    return EMPTY;
    
  static var EMPTY = Bytes.alloc(0);
}


@:jsonStringify(function(chunk) return chunk.toBytes())
@:jsonParse(tink.Chunk.ofBytes)
#if haxe4
@:tink.encode(function(chunk) return chunk.toBytes())
@:tink.decode(tink.Chunk.ofBytes)
#end
@:pure 
@:using(tink.chunk.ChunkTools)
abstract Chunk(ChunkObject) from ChunkObject to ChunkObject {
  
  public var length(get, never):Int;
    inline function get_length()
      return this.getLength();
      
  @:arrayAccess
  public inline function getByte(i:Int):Int
    return this.getByte(i);
      
  public function concat(that:Chunk) 
    return CompoundChunk.cons(this, that);
    
  public inline function cursor()  
    return this.getCursor();
  
  public inline function iterator()
    return new ChunkIterator(this.getCursor());
      
  public inline function sub(pos:Int, len:Int):Chunk 
    return this.slice(pos, pos + len);
      
  public inline function slice(from:Int, to:Int):Chunk 
    return this.slice(from, to);
    
  public inline function blitTo(target:Bytes, offset:Int)
    return this.blitTo(target, offset);
  
  public inline function toHex()
    return this.toBytes().toHex();
    
  @:to public inline function toString()
    return this.toString();
    
  @:to public inline function toBytes()
    return this.toBytes();
  
  #if (nodejs && !macro)
  /**
    Prefer a zero-copy Buffer view when this is a view-backed `ByteChunk`;
    compound / other leaves still materialize via `toBytes()`.
  **/
  @:to public function toBuffer():js.node.Buffer
    return switch #if haxe4 Std.downcast #else Std.instance #end (this, ByteChunk) {
      case null: js.node.Buffer.hxFromBytes(this.toBytes());
      case bc: bc.toBuffer();
    }
  #end
  
  #if (js && !nodejs && !macro)
  @:to inline function castToBlob()
    return toBlob();
  
  /**
    Blob from a contiguous view when possible (skips intermediate `toBytes()`).
    The Blob constructor still copies for isolation.
  **/
  public function toBlob(?opt)
    return switch #if haxe4 Std.downcast #else Std.instance #end (this, ByteChunk) {
      case null: new js.html.Blob([this.toBytes().getData()], opt);
      case bc: bc.toBlob(opt);
    }
  #end
    
  static public function join(chunks:Array<Chunk>)
    return switch chunks {
      case null | []: EMPTY;
      case [v]: v;
      case v:
        var ret = v[0] & v[1];
        for (i in 2...v.length)
          ret = ret & v[i];
        ret;
    }
  
  @:from public static function ofByteArray(a:Array<Int>):Chunk {
    final bytes = Bytes.alloc(a.length);
    for(i => v in a) bytes.set(i, v);
    return ofBytes(bytes);
  }
    
  @:from public static inline function ofBytes(b:Bytes):Chunk 
    return (ByteChunk.of(b) : ChunkObject);
    
  @:from public static inline function ofString(s:String):Chunk 
    return ofBytes(Bytes.ofString(s));
    
  #if (js && !nodejs)
  /**
    Zero-copy wrap of a `DataView` as a `ByteChunk` (aliases caller memory, like `ofBytes`).
    Previously isolated via `ArrayBuffer.slice`; that copy is gone — use `toBytes()` for an owned copy.
  **/
  @:from public static inline function ofDataView(v:js.lib.DataView):Chunk
    return ofUint8Array(new js.lib.Uint8Array(v.buffer, v.byteOffset, v.byteLength));

  /**
    Zero-copy wrap of a `Uint8Array` as a `ByteChunk` (aliases caller memory, like `ofBytes`).
    Previously isolated via `ArrayBuffer.slice`; that copy is gone — use `toBytes()` for an owned copy.
  **/
  @:from public static inline function ofUint8Array(b:js.lib.Uint8Array):Chunk
    return ByteChunk.of(tink.chunk.js.BytesOfView.of(b));

  /**
    Prefer zero-copy when this leaf already spans its entire underlying AB;
    subviews still use `ArrayBuffer.slice` (AB has no offset view).
  **/
  @:to public function toArrayBuffer():js.lib.ArrayBuffer
    return switch #if haxe4 Std.downcast #else Std.instance #end (this, ByteChunk) {
      case null: toBytes().getData();
      case bc: bc.toArrayBuffer();
    }
  #end
    
  #if (nodejs && !macro)
  /**
    Zero-copy wrap of a Node `Buffer` as a `ByteChunk` (aliases caller memory, like `ofBytes`).
    Annotates the Buffer for `Bytes.fastGet` and stores it as the leaf `data` (same bridge
    as `BytesOfView`, without an eager `Bytes` wrapper). Call `toBytes()` for an owned copy.
  **/
  @:from public static inline function ofBuffer(b:js.node.Buffer):Chunk
    return ByteChunk.ofNodeBuffer(b);
  #end
  
  @:from
  public static function ofByte(byte:Int):Chunk {
    var bytes = Bytes.alloc(1);
    bytes.set(0, byte);
    return bytes;
  }
    
  public static function ofHex(s:String):Chunk {
    var length = s.length >> 1;
    var bytes = Bytes.alloc(length);
    for(i in 0...length) bytes.set(i, parseHex(s.substr(i * 2, 2)));
    return bytes;
  }
  
  // Workaround parseInt bug in Haxe3/Lua
  // TODO: actually this is an optimization and can be applied on other targets too
  static inline function parseHex(v:String) {
    #if lua
    return lua.Lua.tonumber(v, 16);
    #else
    return Std.parseInt('0x' + v);
    #end
  }
    
  @:op(a & b) inline static function catChunk(a:Chunk, b:Chunk)
    return a.concat(b);
    
  @:op(a & b) static function rcatString(a:Chunk, b:String)
    return catChunk(a, b);
    
  @:op(a & b) static function lcatString(a:String, b:Chunk)
    return catChunk(a, b);
    
  @:op(a & b) static function lcatBytes(a:Bytes, b:Chunk)
    return catChunk(a, b);
    
  @:op(a & b) static function rcatBytes(a:Chunk, b:Bytes)
    return catChunk(a, b);
    
  @:op(a == b) static function eqChunk(a:Chunk, b:Chunk)
    return a.toString() == b.toString(); // TODO: optimize
    
  @:op(a == b) static function reqString(a:Chunk, b:String)
    return a.toString() == b.toString(); // TODO: optimize
    
  @:op(a == b) static function leqString(a:String, b:Chunk)
    return a.toString() == b.toString(); // TODO: optimize
    
  @:op(a == b) static function leqBytes(a:Bytes, b:Chunk)
    return a.toString() == b.toString(); // TODO: optimize
    
  @:op(a == b) static function reqBytes(a:Chunk, b:Bytes)
    return a.toString() == b.toString(); // TODO: optimize
    
  static public var EMPTY(default, null):Chunk = ((new EmptyChunk() : ChunkObject) : Chunk);//haxe 3.2.1 ¯\_(ツ)_/¯
}