package;

import haxe.io.Bytes;
import tink.unit.*;
import tink.Chunk;

using StringTools;

@:asserts
@:timeout(100000)
class ChunkTest {
  public function new() {}
  
  function compare(string:String, chunk:Chunk, asserts:AssertionBuffer) {
    asserts.assert(string == chunk);
    
    for (start in 0...string.length)
      for (end in start...string.length) {
        asserts.assert(string.substring(start, end) == chunk.slice(start, end));
      }
      
  }
  
  #if (js && !nodejs)
  public function uint8Array() {
    
    var buffer = new js.lib.ArrayBuffer(10);
    var view = new js.lib.DataView(buffer);
    for(i in 0...buffer.byteLength) view.setUint8(i, i);
    var arr = new js.lib.Uint8Array(buffer, 2, 4);
    var chunk:Chunk = arr;
    for(i in 0...4) asserts.assert(chunk[i] == 2 + i);
    asserts.assert(chunk.length == 4);

    // Sub-slice of a view-backed chunk must keep length/bytes correct
    var mid = chunk.slice(1, 3);
    asserts.assert(mid.length == 2);
    asserts.assert(mid[0] == 3);
    asserts.assert(mid[1] == 4);

    // toBytes() is an owned copy; mutating the source view must not affect it
    var owned = chunk.toBytes();
    asserts.assert(owned.length == 4);
    asserts.assert(owned.get(0) == 2);
    arr[0] = 99;
    asserts.assert(chunk[0] == 99); // alias
    asserts.assert(owned.get(0) == 2); // copy isolated

    // Mid-slice toBytes still correct after wrap path
    var midBytes = mid.toBytes();
    asserts.assert(midBytes.length == 2);
    asserts.assert(midBytes.get(0) == 3);
    asserts.assert(midBytes.get(1) == 4);

    // toArrayBuffer: full-buffer view can share AB; subview must be sized correctly
    var full = new js.lib.Uint8Array(8);
    for (i in 0...8) full[i] = i + 1;
    var fullChunk:Chunk = full;
    var fullAb = fullChunk.toArrayBuffer();
    asserts.assert(fullAb.byteLength == 8);
    asserts.assert(fullAb == full.buffer); // zero-copy when leaf spans entire AB

    var subAb = chunk.toArrayBuffer();
    asserts.assert(subAb.byteLength == 4);
    asserts.assert(new js.lib.Uint8Array(subAb)[0] == 99); // current alias value

    // Blob size matches; Blob snapshots (isolation from later mutations)
    var blob = chunk.toBlob();
    asserts.assert(blob.size == 4);
    arr[0] = 1;
    asserts.assert(chunk[0] == 1);

    return asserts.done();
  }
  #end

  #if nodejs
  public function toBufferView() {
    var buf = js.node.Buffer.from([10, 20, 30, 40, 50]);
    var chunk:Chunk = buf;
    var out = chunk.toBuffer();
    asserts.assert(out.length == 5);
    asserts.assert(out[0] == 10);
    asserts.assert(out[4] == 50);
    // Same underlying memory (not necessarily same Buffer instance)
    buf[0] = 11;
    asserts.assert(out[0] == 11);
    buf[0] = 10;

    var mid = chunk.slice(1, 4).toBuffer();
    asserts.assert(mid.length == 3);
    asserts.assert(mid[0] == 20);
    asserts.assert(mid[2] == 40);
    // Slice view aliases same pool; mutate source
    buf[1] = 99;
    asserts.assert(mid[0] == 99);

    // ofBytes-backed: view without going through owned toBytes copy semantics for export
    var bytes = haxe.io.Bytes.alloc(3);
    bytes.set(0, 7);
    bytes.set(1, 8);
    bytes.set(2, 9);
    var fromBytes = Chunk.ofBytes(bytes).toBuffer();
    asserts.assert(fromBytes.length == 3);
    asserts.assert(fromBytes[1] == 8);

    // Compound still correct
    var compound = Chunk.ofBuffer(js.node.Buffer.from([1, 2])) & Chunk.ofBuffer(js.node.Buffer.from([3, 4]));
    var cbuf = compound.toBuffer();
    asserts.assert(cbuf.length == 4);
    asserts.assert(cbuf[0] == 1);
    asserts.assert(cbuf[3] == 4);

    // toBytes remains an owned copy
    var owned = chunk.toBytes();
    buf[0] = 0;
    asserts.assert(owned.get(0) == 10);

    return asserts.done();
  }
  #end
  
  @:variant(function(str:String):Chunk return str)
  #if nodejs
  @:variant(function(str:String):Chunk return js.node.Buffer.from(str))
  #end
  public function chunkTests(create: String -> Chunk) {
    var hello = 'hello, world!';
    var chunk:Chunk = create(hello);
    
    compare(hello, chunk, asserts);
    
    hello += hello;
    chunk = chunk.concat(chunk);
        
    compare(hello, chunk, asserts);

    chunk = chunk.slice(0, 7).concat(chunk.slice(7, 15)).concat(chunk.slice(15, 26));

    asserts.assert(hello == chunk);
    var i = 0;
    for (c in chunk) {
      asserts.assert(hello.charCodeAt(i) == c);
      asserts.assert(hello.charCodeAt(i) == chunk[i]);
      i++;
    }
    
    var bytes = chunk.toBytes();
      
    asserts.assert(hello + hello == chunk & chunk);
    asserts.assert(hello + hello == hello & chunk);
    asserts.assert(hello + hello == chunk & hello);
    asserts.assert(hello + hello == chunk & bytes);
    asserts.assert(hello + hello == bytes & chunk);
      
    for (i in 0...3) {
      chunk = chunk.concat(chunk);
      hello += hello;
    }
    compare(hello, chunk, asserts);  
    return asserts.done();
  }
  
  @:variant(this.randomBytes(256))
  #if nodejs
  @:variant(this.randomBuffer(256))
  #end
  public function issue9(chunk:Chunk) {
    var bytes = Bytes.alloc(256);
    for(i in 0...bytes.length) bytes.set(i, Std.random(0xff));
    var chunk:Chunk = Chunk.EMPTY;
    for(i in 0...10000) chunk = chunk & chunk;
    var out = Bytes.alloc(chunk.length);
    chunk.blitTo(out, 0);
    var data = out.getData();
    
    for(i in 0...chunk.length)
      switch [chunk[i], Bytes.fastGet(data, i)] {
        case [expected, actual] if(expected != actual):
          asserts.fail(new tink.core.Error('Expected $expected but got $actual at position $i'));
        case _:
      }
    return asserts.done();
  }
  
  @:variant('00')
  @:variant('ff')
  @:variant('00ff')
  @:variant('ffff')
  public function ofHex(value:String) {
    asserts.assert(Chunk.ofHex(value).toHex() == value);
    return asserts.done();
  }
  
  function randomBytes(size:Int) {
    var bytes = haxe.io.Bytes.alloc(256);
    for(i in 0...bytes.length) bytes.set(i, Std.random(0xff));
    return bytes;
  }
  
  #if nodejs
  function randomBuffer(size:Int) {
    var buffer = js.node.Buffer.alloc(256);
    for(i in 0...buffer.length) buffer[i] = Std.random(0xff);
    return buffer;
  }
  #end
}