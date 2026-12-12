-- Do not let a mod warning cover the native Android intro video.
local M = {}

function M.Run(frontend, callback)
    if not frontend then return callback() end
    if frontend._android_modchecks_state then return end
    frontend._android_modchecks_state = "pending"

    local MovieDialog = require("screens/moviedialog")
    local waiting_logged = false
    local function TryRun()
        -- A pending callback belongs only to the frontend that scheduled it.
        if TheFrontEnd ~= frontend then return end
        for _, screen in ipairs(frontend.screenstack) do
            -- MovieDialog inherits the generic BigPopupDialogScreen name.
            -- Class identity is needed even after native playback has ended.
            if getmetatable(screen) == MovieDialog then
                if not waiting_logged then
                    print("[DS_STAGE4_INTRO] MODCHECKS_WAITING_FOR_MOVIE")
                    waiting_logged = true
                end
                scheduler:ExecuteInTime(0.05, TryRun)
                return
            end
        end

        -- PushScreen/PopScreen can synchronously reenter frontend updates.
        frontend._android_modchecks_state = "done"
        print("[DS_STAGE4_INTRO] MODCHECKS_BEGIN movie=" .. tostring(TheSim:IsMoviePlaying()))
        callback()
        print("[DS_MOBILE] ACTIVE_MODS=" .. table.concat(ModManager:GetEnabledModNames(), ","))
        print("[DS_STAGE4_INTRO] MODCHECKS_DONE")
    end

    TryRun()
end

return M
