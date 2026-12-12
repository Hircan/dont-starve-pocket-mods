const assert=require('node:assert/strict');
function patch(bytes){
 const source=bytes.toString('utf8');
 const marker='print( "\\tFE assets already loaded" )';
 assert.equal(source.split(marker).length,3,'Expected Android and desktop frontend cache branches');
 // Only the first occurrence belongs to the early-return mobile branch.
 return Buffer.from(source.replace(marker,marker+'\n\t\t\t\t-- Native prefab registration can remain marked while its frontend handles are stale.\n\t\t\t\tTheSim:UnloadPrefabs(FRONTEND_PREFABS)\n\t\t\t\tTheSim:LoadPrefabs(FRONTEND_PREFABS)'));
}
function patchFrontend(bytes){
 const source=bytes.toString('utf8');
 const marker='if APP_REGION == "SCEC" then';
 assert.equal(source.split(marker).length,3,'Expected two base frontend region branches');
 let block='-- Shared Android menu resources also required after DLC -> base frontend reset.\nif PLATFORM == "Android" then\n';
 for(const name of ['ios_menu','ios_shield','iphone_menu','iphone_shield','iphone4_menu','tencent_shield']){
  block+=` table.insert(assets, Asset("ATLAS", "images/${name}.xml"))\n table.insert(assets, Asset("IMAGE", "images/${name}.tex"))\n`;
 }
 return Buffer.from(source.replace(marker,block+'end\n'+marker));
}
module.exports={patch,patchFrontend};
