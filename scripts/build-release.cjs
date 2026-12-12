'use strict';
// Build the GitHub release files from this repository:
//   dist/DS_Pocket_Patcher.zip   PC patcher (with the all-mods ZIP inside)
//   dist/DS_Pocket_Mods_All.zip  every mod in one import file
//   dist/mobile_<name>.zip       one import file per mod
// Usage: node scripts/build-release.cjs
const fs=require('node:fs'),path=require('node:path'),zlib=require('node:zlib'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'..'),dist=path.join(root,'dist');
fs.rmSync(dist,{recursive:true,force:true});fs.mkdirSync(dist,{recursive:true});

// Minimal ZIP writer (deflate, UTF-8 names). The in-game importer accepts these.
const crcTable=new Int32Array(256).map((_,n)=>{let c=n;for(let k=0;k<8;k++)c=c&1?0xEDB88320^(c>>>1):c>>>1;return c;});
const crc32=b=>{let c=-1;for(const x of b)c=crcTable[(c^x)&255]^(c>>>8);return (c^-1)>>>0;};
function writeZip(file,entries){
 const parts=[],central=[];let offset=0;
 for(const [name,data] of entries){
  const n=Buffer.from(name),raw=zlib.deflateRawSync(data,{level:9}),crc=crc32(data);
  const l=Buffer.alloc(30);l.writeUInt32LE(0x04034b50);l.writeUInt16LE(20,4);l.writeUInt16LE(0x800,6);l.writeUInt16LE(8,8);l.writeUInt16LE(0x21,12);
  l.writeUInt32LE(crc,14);l.writeUInt32LE(raw.length,18);l.writeUInt32LE(data.length,22);l.writeUInt16LE(n.length,26);
  const c=Buffer.alloc(46);c.writeUInt32LE(0x02014b50);c.writeUInt16LE(20,4);c.writeUInt16LE(20,6);c.writeUInt16LE(0x800,8);c.writeUInt16LE(8,10);c.writeUInt16LE(0x21,14);
  c.writeUInt32LE(crc,16);c.writeUInt32LE(raw.length,20);c.writeUInt32LE(data.length,24);c.writeUInt16LE(n.length,28);c.writeUInt32LE(offset,42);
  parts.push(l,n,raw);central.push(c,n);offset+=30+n.length+raw.length;
 }
 const cd=Buffer.concat(central),end=Buffer.alloc(22);end.writeUInt32LE(0x06054b50);end.writeUInt16LE(entries.length,8);end.writeUInt16LE(entries.length,10);
 end.writeUInt32LE(cd.length,12);end.writeUInt32LE(offset,16);
 fs.writeFileSync(file,Buffer.concat([...parts,cd,end]));
 return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}
function files(dir,prefix){const out=[];for(const e of fs.readdirSync(dir,{withFileTypes:true}).sort((a,b)=>a.name.localeCompare(b.name))){
 const p=path.join(dir,e.name),r=prefix+e.name;if(e.isDirectory())out.push(...files(p,r+'/'));else out.push([r,fs.readFileSync(p)]);}return out;}

const sums=[],all=[];
for(const id of fs.readdirSync(path.join(root,'mods')).sort()){
 const entries=files(path.join(root,'mods',id),id+'/');
 if(!entries.some(([n])=>n===id+'/modinfo.lua')||!entries.some(([n])=>n===id+'/modmain.lua'))throw new Error(id+': modinfo.lua/modmain.lua missing');
 all.push(...entries);sums.push([id+'.zip',writeZip(path.join(dist,id+'.zip'),entries)]);
}
const allZip=writeZip(path.join(dist,'DS_Pocket_Mods_All.zip'),all);sums.push(['DS_Pocket_Mods_All.zip',allZip]);
const patcher=files(path.join(root,'patcher'),'DS_Pocket_Patcher/').filter(([n])=>!n.startsWith('DS_Pocket_Patcher/android-helper/'));
patcher.push(['DS_Pocket_Patcher/mods/DS_Mobile_Mods.zip',fs.readFileSync(path.join(dist,'DS_Pocket_Mods_All.zip'))]);
sums.push(['DS_Pocket_Patcher.zip',writeZip(path.join(dist,'DS_Pocket_Patcher.zip'),patcher)]);
fs.writeFileSync(path.join(dist,'SHA256SUMS.txt'),sums.map(([n,h])=>h+'  '+n).join('\n')+'\n');
for(const [n,h] of sums)console.log(h.slice(0,16),n,fs.statSync(path.join(dist,n)).size);
