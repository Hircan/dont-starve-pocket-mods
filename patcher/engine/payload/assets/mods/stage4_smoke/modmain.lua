local assert = GLOBAL.assert
local require = GLOBAL.require
assert(GLOBAL.MODS_ENABLED == true, "Android mods must be enabled")
assert(modinfo.api_version == 6 and not modinfo.failed and not modinfo.old,
    "Mod metadata was not accepted by the original loader")
print("[DS_STAGE4] MODINFO_OK")
print("[DS_MODUI] SMOKE_CONFIG value=" .. tostring(GetModConfigData("diagnostic")))
modimport("smoke_import.lua")
assert(env.stage4_import_ready == true, "modimport did not share the mod environment")
local module = require("stage4_smoke_module")
assert(module.loader_test == "stage4", "Mod-local require failed")
print("[DS_STAGE4] REQUIRE_OK")
AddGamePostInit(function()
    print("[DS_STAGE4] GAMEPOSTINIT_OK")
end)
print("[DS_STAGE4] MODMAIN_OK")
