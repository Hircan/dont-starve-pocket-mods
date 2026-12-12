'use strict';
// DS Pocket patcher engine: turns the player's own Play Store APKs of
// Don't Starve: Pocket Edition 1.19.22 into unsigned patched APKs.
// It carries no game files: every change below finds an anchor in the
// player's copy and edits it there, or adds files we wrote ourselves.
// Signing and installing are done by patcher.ps1 with the player's own key.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),{spawnSync}=require('node:child_process');
const here=__dirname;
const zip=require('./lib/zip.cjs'),manifest=require('./lib/patch-manifest.cjs'),activity=require('./lib/patch-activity.cjs'),frontend=require('./lib/patch-mobile-assets.cjs');

// SHA-256 of the Play Store 1.19.22 files the anchors were written against.
const KNOWN={
 'base.apk':'66be955ea41481763c1b56399fce824b84449fd94e9048088eb7d5432e7d9873',
 'split_assets_dsandroid.apk':'2f2b1e1e31a7eeb67f596f60d49f60e66e0a9ea8c3d17d39a05c7013b1f2858f'};

function once(s,from,to){assert.equal(s.split(from).length,2,`Expected one patch anchor: ${from.slice(0,80)}`);return s.replace(from,to);}

// Stage 3 (optional): stack sizes 10/20/40 -> 99, same length.
function stack99(payload){
 let text=payload.toString('utf8');
 for(const [key,value] of [['LARGEITEM',10],['MEDITEM',20],['SMALLITEM',40]]){
  const re=new RegExp(`(\\bSTACK_SIZE_${key}\\s*=\\s*)${value}(\\s*,)`,'g');
  assert.equal([...text.matchAll(re)].length,1,`expected one original ${key}=${value}`);
  text=text.replace(re,(_,a,b)=>a+'99'+b);
 }
 const out=Buffer.from(text,'utf8');assert.equal(out.length,payload.length);return out;
}

// Stage 4 + mobile mod UI + import bridge: the Lua edits, in build order.
function editMain(m){
 m=once(m,' and PLATFORM ~= "Android"','');
 m=once(m,'require("mods")','if PLATFORM == "Android" then require("mobilemods") end\r\nrequire("mods")');
 const startup=/else\r?\n\tKnownModIndex:Load\(function\(\)[\s\S]*?\tend\)\r?\nend/;
 const start=m.match(startup);assert(start,'Mod index startup block missing');
 const original=start[0].slice('else'.length).replace(/\r?\nend$/,'');
 return m.replace(startup,'else\r\n    local function LoadModIndex()'+original+'\r\n    end\r\n    if PLATFORM == "Android" then\r\n        require("mobilemods").WhenReady(LoadModIndex)\r\n    else\r\n        LoadModIndex()\r\n    end\r\nend');
}
function editModIndex(i){
 i=once(i,'local mod_config_path = "mod_config_data/"','local mobilemods = PLATFORM == "Android" and require("mobilemods") or nil\r\nlocal function GetModDirectoryNames()\r\n    if mobilemods then return mobilemods.GetModDirectoryNames() end\r\n    return TheSim:GetModDirectoryNames()\r\nend\r\n\r\nlocal mod_config_path = "mod_config_data/"');
 assert.equal((i.match(/= TheSim:GetModDirectoryNames\(\)/g)||[]).length,2);
 i=i.replace(/= TheSim:GetModDirectoryNames\(\)/g,'= GetModDirectoryNames()');
 return once(i,'local mod_config_path = "mod_config_data/"','local mod_config_path = PLATFORM == "Android" and "mobile_mod_config_" or "mod_config_data/"');
}
function editMainFunctions(f){
 const checks=/^function Check_Mods\(\)\r?\n[\s\S]*?^end\r?$/gm;
 assert.equal([...f.matchAll(checks)].length,1,'Expected original Check_Mods function');
 return f.replace(checks,o=>o.replace('function Check_Mods()','local function RunModChecks()')+
  '\r\n\r\nfunction Check_Mods()\r\n    if PLATFORM == "Android" and MODS_ENABLED then\r\n        return require("mobilemodstartup").Run(TheFrontEnd, RunModChecks)\r\n    end\r\n    return RunModChecks()\r\nend');
}
function editMainScreen(s){
 const old='    table.insert( menu_items, {text=STRINGS.UI.MAINSCREEN.SETTINGS, cb= function() self:Settings() end})';
 s=once(s,old,old+'\r\n    if PLATFORM == "Android" then\r\n        table.insert(menu_items, {text="모드", cb=function() TheFrontEnd:PushScreen(require("screens/mobilemodsscreen")()) end})\r\n    end');
 s=once(s,'function MainScreen:MainMenu()','function MainScreen:MainMenu()\r\n    if PLATFORM == "Android" then self.menu:SetScale(1.2) end');
 const options=/function MainScreen:DoOptionsMenu\(\)[\s\S]*?\r?\nend/;
 const block=s.match(options);assert(block,'Options submenu missing');
 return s.replace(options,block[0].replace(/\r?\nend$/,'\r\n    if PLATFORM == "Android" then\r\n        self.menu:SetScale(1.0)\r\n        self.menu:SetPosition(-440, -290, 0)\r\n    end\r\nend'));
}

function walk(dir,base=dir,out=new Map()){
 for(const e of fs.readdirSync(dir,{withFileTypes:true}).sort((a,b)=>a.name.localeCompare(b.name))){
  const p=path.join(dir,e.name);
  if(e.isDirectory())walk(p,base,out);else out.set(path.relative(base,p).replaceAll('\\','/'),fs.readFileSync(p));
 }
 return out;
}

function assetsEdits(a,opts){
 const get=n=>{const e=a.entries.find(x=>x.name===n);assert(e,'Missing '+n);return e.payload;};
 const text=n=>get(n).toString('utf8');
 const replacements=new Map(),additions=new Map();
 if(opts.stack99)for(const n of ['assets/scripts/tuning.lua','assets/DLC0001/scripts/tuning.lua'])replacements.set(n,stack99(get(n)));
 replacements.set('assets/scripts/main.lua',Buffer.from(editMain(text('assets/scripts/main.lua'))));
 replacements.set('assets/scripts/modindex.lua',Buffer.from(editModIndex(text('assets/scripts/modindex.lua'))));
 replacements.set('assets/scripts/mainfunctions.lua',Buffer.from(editMainFunctions(text('assets/scripts/mainfunctions.lua'))));
 replacements.set('assets/scripts/screens/mainscreen_ps4.lua',Buffer.from(editMainScreen(text('assets/scripts/screens/mainscreen_ps4.lua'))));
 replacements.set('assets/scripts/gamelogic.lua',frontend.patch(get('assets/scripts/gamelogic.lua')));
 replacements.set('assets/DLC0001/scripts/gamelogic.lua',frontend.patch(get('assets/DLC0001/scripts/gamelogic.lua')));
 replacements.set('assets/scripts/prefabs/frontend.lua',frontend.patchFrontend(get('assets/scripts/prefabs/frontend.lua')));
 for(const [n,b] of walk(path.join(here,'payload'))){
  assert(n.startsWith('assets/'),'payload outside assets: '+n);
  assert(!a.entries.some(x=>x.name===n),'payload would replace a game file: '+n);
  additions.set(n,b);
 }
 return {replacements,additions};
}

function baseEdits(a,opts,work){
 const dex=a.entries.find(x=>x.name==='classes.dex');assert(dex,'Missing classes.dex');
 assert(!a.entries.some(x=>x.name==='classes2.dex'),'base.apk already has classes2.dex (already patched?)');
 const smaliIn=path.join(work,'smali'),dexIn=path.join(work,'classes.dex'),dexOut=path.join(work,'modified-classes.dex');
 fs.rmSync(smaliIn,{recursive:true,force:true});fs.writeFileSync(dexIn,dex.payload);
 const java=(args,label)=>{const r=spawnSync(opts.java,args,{encoding:'utf8',maxBuffer:64<<20});if(r.status!==0)throw Error(label+' failed: '+(r.stderr||r.stdout).slice(-2000));};
 java(['-Xmx1g','-cp',opts.smaliCp,'org.jf.baksmali.Main','disassemble',dexIn,'--api','36','-o',smaliIn],'baksmali');
 const rel=path.join(smaliIn,'com','kleientertainment','doNotStarvePocket','DoNotStarveActivity.smali');
 fs.writeFileSync(rel,activity.patch(fs.readFileSync(rel,'utf8')));
 java(['-Xmx1g','-cp',opts.smaliCp,'org.jf.smali.Main','assemble','--api','21','-o',dexOut,smaliIn],'smali');
 const replacements=new Map([['classes.dex',fs.readFileSync(dexOut)],['AndroidManifest.xml',manifest.patch(a.entries.find(x=>x.name==='AndroidManifest.xml').payload)]]);
 const additions=new Map([['classes2.dex',fs.readFileSync(path.join(here,'helper','classes2.dex'))]]);
 return {replacements,additions};
}

function run(opts){
 fs.mkdirSync(opts.out,{recursive:true});const work=path.join(opts.out,'_work');fs.mkdirSync(work,{recursive:true});
 const inputs=fs.readdirSync(opts.in).filter(n=>/\.apk$/i.test(n)).sort();
 for(const n of Object.keys(KNOWN))assert(inputs.includes(n),`Missing ${n}: pull every APK of the installed game`);
 const report={unknownHashes:[],files:[]};
 for(const name of inputs){
  const file=path.join(opts.in,name),a=zip.read(file);
  if(KNOWN[name]&&a.sha256!==KNOWN[name])report.unknownHashes.push(name);
  let edits={replacements:new Map(),additions:new Map()};
  if(name==='split_assets_dsandroid.apk')edits=assetsEdits(a,opts);
  if(name==='base.apk')edits=baseEdits(a,opts,work);
  const out=path.join(opts.out,name);
  zip.write(out,a,edits.replacements,edits.additions);zip.read(out);
  report.files.push({name,input:a.sha256,changed:[...edits.replacements.keys()],added:edits.additions.size});
 }
 fs.rmSync(work,{recursive:true,force:true});
 return report;
}

if(require.main===module){
 const arg=k=>{const i=process.argv.indexOf(k);return i>0?process.argv[i+1]:undefined;};
 const opts={in:arg('--in'),out:arg('--out'),java:arg('--java'),smaliCp:arg('--smali-cp'),stack99:process.argv.includes('--stack99')};
 if(!opts.in||!opts.out||!opts.java||!opts.smaliCp){console.error('usage: patch.cjs --in DIR --out DIR --java java.exe --smali-cp CP [--stack99]');process.exit(2);}
 try{const r=run(opts);console.log(JSON.stringify(r));console.log('PATCH PASS');}
 catch(e){console.error('PATCH FAILED: '+e.message);process.exit(1);}
}
module.exports={run,KNOWN};
