'use strict';
const fs=require('node:fs'),zlib=require('node:zlib'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const signature=n=>n==='stamp-cert-sha256'||/^META-INF\/(?:MANIFEST\.MF|[^/]+\.(?:SF|RSA|DSA|EC))$/i.test(n);
function read(file) {
  const b=fs.readFileSync(file); let end=-1;
  for(let p=b.length-22;p>=Math.max(0,b.length-65557);--p) if(b.readUInt32LE(p)===0x06054b50&&p+22+b.readUInt16LE(p+20)===b.length){end=p;break;}
  assert(end>=0,'ZIP end missing');
  assert.equal(b.readUInt32LE(end+4),0,'Multi-disk unsupported');
  const count=b.readUInt16LE(end+10),cd=b.readUInt32LE(end+16);assert.notEqual(count,65535,'ZIP64 unsupported');
  assert.equal(b.readUInt16LE(end+8),count);assert.equal(cd+b.readUInt32LE(end+12),end);
  const entries=[];const seen=new Set();let c=cd;
  for(let i=0;i<count;i++){
    assert.equal(b.readUInt32LE(c),0x02014b50);
    const nl=b.readUInt16LE(c+28),el=b.readUInt16LE(c+30),cl=b.readUInt16LE(c+32),n=b.subarray(c+46,c+46+nl).toString('utf8');
    assert(!seen.has(n),'Duplicate ZIP member');seen.add(n);
    const method=b.readUInt16LE(c+10),flags=b.readUInt16LE(c+8),crc=b.readUInt32LE(c+16),size=b.readUInt32LE(c+20),len=b.readUInt32LE(c+24),pos=b.readUInt32LE(c+42);
    assert(![size,len,pos].includes(0xffffffff),'ZIP64 unsupported');assert.equal(flags&1,0,'Encrypted ZIP unsupported');
    assert.equal(flags&8,0,'ZIP descriptors unsupported by this build tool');
    assert.equal(b.readUInt32LE(pos),0x04034b50);assert.equal(b.readUInt16LE(pos+6),flags);assert.equal(b.readUInt16LE(pos+8),method);
    const lnl=b.readUInt16LE(pos+26),lel=b.readUInt16LE(pos+28),start=pos+30+lnl+lel;
    assert.equal(b.subarray(pos+30,pos+30+lnl).toString('utf8'),n);assert(start+size<=cd);
    assert.equal(b.readUInt32LE(pos+14),crc);assert.equal(b.readUInt32LE(pos+18),size);assert.equal(b.readUInt32LE(pos+22),len);
    const raw=b.subarray(start,start+size);assert(method===0||method===8,'Unsupported compression');
    const payload=method===0?raw:zlib.inflateRawSync(raw);assert.equal(payload.length,len);assert.equal(zlib.crc32(payload),crc,`CRC ${n}`);
    entries.push({name:n,method,flags,payload,raw,local:Buffer.from(b.subarray(pos,start)),central:Buffer.from(b.subarray(c,c+46+nl+el+cl))});
    c+=46+nl+el+cl;
  }
  assert.equal(c,end);return {entries,sha256:sha(b),comment:Buffer.from(b.subarray(end+22))};
}
function newEntry(name,payload){
  assert(/^[A-Za-z0-9_./-]+$/.test(name)&&!name.split('/').some(x=>x==='.'||x==='..'),'Invalid ZIP path');
  const n=Buffer.from(name),l=Buffer.alloc(30+n.length),c=Buffer.alloc(46+n.length);
  l.writeUInt32LE(0x04034b50);l.writeUInt16LE(20,4);l.writeUInt16LE(0x800,6);l.writeUInt16LE(0x21,12);l.writeUInt16LE(n.length,26);n.copy(l,30);
  c.writeUInt32LE(0x02014b50);c.writeUInt16LE(20,4);c.writeUInt16LE(20,6);c.writeUInt16LE(0x800,8);c.writeUInt16LE(0x21,14);c.writeUInt16LE(n.length,28);n.copy(c,46);
  return {name,method:0,flags:0x800,payload,raw:payload,local:l,central:c};
}
function write(file,original,replacements,additions){
  const entries=original.entries.filter(e=>!signature(e.name));
  const chunks=[],central=[];let offset=0;
  for(const [n,b] of additions){assert(!entries.some(e=>e.name===n),'Added member already exists');entries.push(newEntry(n,b));}
  for(const e of entries){
    const changed=replacements.has(e.name),payload=changed?replacements.get(e.name):e.payload;
    const raw=changed?(e.method===0?payload:zlib.deflateRawSync(payload)):e.raw;
    const l=Buffer.from(e.local),c=Buffer.from(e.central),crc=zlib.crc32(payload);
    l.writeUInt32LE(crc,14);l.writeUInt32LE(raw.length,18);l.writeUInt32LE(payload.length,22);
    c.writeUInt32LE(crc,16);c.writeUInt32LE(raw.length,20);c.writeUInt32LE(payload.length,24);c.writeUInt32LE(offset,42);
    chunks.push(l,raw);central.push(c);offset+=l.length+raw.length;
  }
  const cd=offset,cs=central.reduce((n,b)=>n+b.length,0),end=Buffer.alloc(22+original.comment.length);
  assert(entries.length<65535&&cd+cs<0xffffffff,'ZIP32 limit exceeded');
  end.writeUInt32LE(0x06054b50);end.writeUInt16LE(entries.length,8);end.writeUInt16LE(entries.length,10);end.writeUInt32LE(cs,12);end.writeUInt32LE(cd,16);end.writeUInt16LE(original.comment.length,20);original.comment.copy(end,22);
  const fd=fs.openSync(file,'w');try{for(const b of [...chunks,...central,end])fs.writeFileSync(fd,b);}finally{fs.closeSync(fd);}
}
module.exports={read,write,sha,signature};
