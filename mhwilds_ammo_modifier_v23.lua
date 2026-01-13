-- MH Wilds Ammo Modifier v23
-- Features:
--   1. Change damage type (SHOT -> SLASH/BLOW)
--   2. Change element type (Fire/Water/Ice/Thunder/Dragon)
--   3. Add status ailments (Poison/Paralyze/Sleep/Blast/Bleed/Stun)
--   4. Remove distance damage falloff
--   5. GUI for configuration

local TAG = "[AmmoMod] "

-- ========== Configuration ==========
local config = {
    -- Target ammo types
    enable_normal = true,
    enable_spread = true,
    enable_pierce = true,
    
    -- Action Type: 1=SLASH, 2=BLOW, 3=SHOT
    enable_action_change = true,
    target_action_type = 1,
    
    -- Element Type
    enable_element_change = false,
    target_element_type = 0,  -- 0=None, 1=Fire, 2=Water, 3=Thunder, 4=Ice, 5=Dragon
    element_value = 50.0,
    
    -- Status Ailments
    enable_status_change = false,
    poison_value = 0.0,
    paralyze_value = 0.0,
    sleep_value = 0.0,
    blast_value = 0.0,
    bleed_value = 0.0,
    stun_value = 0.0,
    
    -- Distance Falloff
    enable_no_falloff = false,
    
    -- Debug
    enable_logs = false,
    
    -- GUI
    show_window = false
}

-- ========== Constants ==========
local SHELL_NORMAL = 1
local SHELL_SPREAD = 2
local SHELL_PIERCE = 3

local SHELL_NAMES = {
    [1] = "Normal",
    [2] = "Spread",
    [3] = "Pierce"
}

local ACTION_SLASH = 1
local ACTION_BLOW = 2
local ACTION_SHOT = 3

local ACTION_NAMES = {
    [1] = "SLASH",
    [2] = "BLOW",
    [3] = "SHOT"
}

-- Element types (app.HitDef.ATTR)
local ELEM_NONE = 0
local ELEM_FIRE = 1
local ELEM_WATER = 2
local ELEM_THUNDER = 3
local ELEM_ICE = 4
local ELEM_DRAGON = 5

local ELEM_NAMES = {
    [0] = "None",
    [1] = "Fire",
    [2] = "Water",
    [3] = "Thunder",
    [4] = "Ice",
    [5] = "Dragon"
}

-- ========== Helper Functions ==========
local function dbg(msg)
    if config.enable_logs then
        log.info(TAG .. tostring(msg))
    end
end

local function is_target_shell(shell_type)
    if shell_type == SHELL_NORMAL and config.enable_normal then return true end
    if shell_type == SHELL_SPREAD and config.enable_spread then return true end
    if shell_type == SHELL_PIERCE and config.enable_pierce then return true end
    return false
end

-- ========== Stats ==========
local stats = {
    action_changes = 0,
    element_changes = 0,
    status_changes = 0,
    falloff_removes = 0
}

-- ========== Hooks ==========
local shell_type_def = sdk.find_type_definition("app.mcShellPlGun")
if shell_type_def == nil then
    log.error(TAG .. "Cannot find app.mcShellPlGun")
    return
end

-- Hook 1: onStart - Remove distance falloff
local on_start = shell_type_def:get_method("onStart")
if on_start then
    sdk.hook(on_start,
        function(args)
            if not config.enable_no_falloff then return end
            
            local this = sdk.to_managed_object(args[2])
            if this == nil then return end
            
            local shell_type = this:call("get_ShellType")
            if shell_type == nil or not is_target_shell(shell_type) then return end
            
            local param = this:get_field("_ParamGun")
            if param == nil then return end
            
            -- Modify ALL 4 fields (both heavy and light bowgun)
            param:set_field("_Before_Critical_AttackRate", 1.0)
            param:set_field("_After_Critical_AttackRate", 1.0)
            param:set_field("_Before_Critical_AttackRate_Light", 1.0)
            param:set_field("_After_Critical_AttackRate_Light", 1.0)
            
            stats.falloff_removes = stats.falloff_removes + 1
            dbg(SHELL_NAMES[shell_type] .. ": Falloff removed")
        end,
        function(retval) return retval end
    )
    log.info(TAG .. "Hook onStart OK")
end

-- Hook 2: evAtkPreProcess - Change ACTION_TYPE, Element, and Status
local ev_atk = shell_type_def:get_method("evAtkPreProcess")
if ev_atk then
    sdk.hook(ev_atk,
        function(args)
            local this = sdk.to_managed_object(args[2])
            local hit_info = sdk.to_managed_object(args[3])
            
            if this == nil or hit_info == nil then return end
            
            local ok, shell_type = pcall(function() return this:call("get_ShellType") end)
            if not ok or shell_type == nil or not is_target_shell(shell_type) then return end
            
            local atk_data = hit_info:get_field("<AttackData>k__BackingField")
            if atk_data == nil then return end
            
            local shell_name = SHELL_NAMES[shell_type] or "Unknown"
            
            -- Change Action Type
            if config.enable_action_change then
                local current_action = atk_data:get_field("_ActionType")
                if current_action ~= config.target_action_type then
                    local old_name = ACTION_NAMES[current_action] or tostring(current_action)
                    local new_name = ACTION_NAMES[config.target_action_type] or tostring(config.target_action_type)
                    
                    atk_data:set_field("_ActionType", config.target_action_type)
                    stats.action_changes = stats.action_changes + 1
                    dbg(shell_name .. ": " .. old_name .. " -> " .. new_name)
                end
            end
            
            -- Change Element Type
            if config.enable_element_change then
                local current_attr = atk_data:get_field("_AttackAttr")
                
                -- Set element type
                if current_attr ~= config.target_element_type then
                    local old_elem = ELEM_NAMES[current_attr] or tostring(current_attr)
                    local new_elem = ELEM_NAMES[config.target_element_type] or tostring(config.target_element_type)
                    
                    atk_data:set_field("_AttackAttr", config.target_element_type)
                    dbg(shell_name .. " Element: " .. old_elem .. " -> " .. new_elem)
                end
                
                -- Set element value if we have an element
                if config.target_element_type ~= ELEM_NONE and config.element_value > 0 then
                    atk_data:set_field("_AttrValue", config.element_value)
                    atk_data:set_field("_OriginalAttr", config.element_value)
                    stats.element_changes = stats.element_changes + 1
                end
            end
            
            -- Change Status Ailments
            if config.enable_status_change then
                local status_changed = false
                
                if config.poison_value > 0 then
                    atk_data:set_field("_PoisonDamage", config.poison_value)
                    status_changed = true
                end
                
                if config.paralyze_value > 0 then
                    atk_data:set_field("_ParalyseDamage", config.paralyze_value)
                    status_changed = true
                end
                
                if config.sleep_value > 0 then
                    atk_data:set_field("_SleepDamage", config.sleep_value)
                    status_changed = true
                end
                
                if config.blast_value > 0 then
                    atk_data:set_field("_BlastDamage", config.blast_value)
                    status_changed = true
                end
                
                if config.bleed_value > 0 then
                    atk_data:set_field("_BleedDamage", config.bleed_value)
                    status_changed = true
                end
                
                if config.stun_value > 0 then
                    atk_data:set_field("_StunDamage", config.stun_value)
                    status_changed = true
                end
                
                if status_changed then
                    stats.status_changes = stats.status_changes + 1
                    dbg(shell_name .. ": Status applied")
                end
            end
        end,
        function(retval) return retval end
    )
    log.info(TAG .. "Hook evAtkPreProcess OK")
end

-- ========== GUI ==========
re.on_draw_ui(function()
    if imgui.tree_node("Ammo Modifier v23") then
        local changed = false
        changed, config.show_window = imgui.checkbox("Show Config Window", config.show_window)
        imgui.tree_pop()
    end
end)

re.on_frame(function()
    if not config.show_window then return end
    
    config.show_window = imgui.begin_window("Ammo Modifier v23", config.show_window, 0)
    
    if config.show_window then
        -- Target Ammo Section
        if imgui.collapsing_header("Target Ammo") then
            local changed
            changed, config.enable_normal = imgui.checkbox("Normal (Tong Chang)", config.enable_normal)
            changed, config.enable_spread = imgui.checkbox("Spread (San Dan)", config.enable_spread)
            changed, config.enable_pierce = imgui.checkbox("Pierce (Guan Tong)", config.enable_pierce)
        end
        
        imgui.separator()
        
        -- Damage Type Section
        if imgui.collapsing_header("Damage Type") then
            local changed
            changed, config.enable_action_change = imgui.checkbox("Enable Damage Type Change", config.enable_action_change)
            
            if config.enable_action_change then
                imgui.text("Current: " .. (ACTION_NAMES[config.target_action_type] or "?"))
                
                if imgui.button("SLASH##action") then config.target_action_type = ACTION_SLASH end
                imgui.same_line()
                if imgui.button("BLOW##action") then config.target_action_type = ACTION_BLOW end
                imgui.same_line()
                if imgui.button("SHOT##action") then config.target_action_type = ACTION_SHOT end
            end
        end
        
        imgui.separator()
        
        -- Element Type Section
        if imgui.collapsing_header("Element Type") then
            local changed
            changed, config.enable_element_change = imgui.checkbox("Enable Element Change", config.enable_element_change)
            
            if config.enable_element_change then
                imgui.text("Current: " .. (ELEM_NAMES[config.target_element_type] or "?"))
                
                if imgui.button("None##elem") then config.target_element_type = ELEM_NONE end
                imgui.same_line()
                if imgui.button("Fire##elem") then config.target_element_type = ELEM_FIRE end
                imgui.same_line()
                if imgui.button("Water##elem") then config.target_element_type = ELEM_WATER end
                
                if imgui.button("Thunder##elem") then config.target_element_type = ELEM_THUNDER end
                imgui.same_line()
                if imgui.button("Ice##elem") then config.target_element_type = ELEM_ICE end
                imgui.same_line()
                if imgui.button("Dragon##elem") then config.target_element_type = ELEM_DRAGON end
                
                imgui.spacing()
                changed, config.element_value = imgui.slider_float("Element Value", config.element_value, 0.0, 200.0)
            end
        end
        
        imgui.separator()
        
        -- Status Ailments Section
        if imgui.collapsing_header("Status Ailments") then
            local changed
            changed, config.enable_status_change = imgui.checkbox("Enable Status Change", config.enable_status_change)
            
            if config.enable_status_change then
                changed, config.poison_value = imgui.slider_float("Poison (Du)", config.poison_value, 0.0, 100.0)
                changed, config.paralyze_value = imgui.slider_float("Paralyze (Ma Bi)", config.paralyze_value, 0.0, 100.0)
                changed, config.sleep_value = imgui.slider_float("Sleep (Shui Mian)", config.sleep_value, 0.0, 100.0)
                changed, config.blast_value = imgui.slider_float("Blast (Bao Po)", config.blast_value, 0.0, 100.0)
                changed, config.bleed_value = imgui.slider_float("Bleed (Chu Xue)", config.bleed_value, 0.0, 100.0)
                changed, config.stun_value = imgui.slider_float("Stun (Hun)", config.stun_value, 0.0, 100.0)
                
                imgui.spacing()
                if imgui.button("Reset All Status") then
                    config.poison_value = 0.0
                    config.paralyze_value = 0.0
                    config.sleep_value = 0.0
                    config.blast_value = 0.0
                    config.bleed_value = 0.0
                    config.stun_value = 0.0
                end
            end
        end
        
        imgui.separator()
        
        -- Distance Falloff Section
        if imgui.collapsing_header("Distance Falloff") then
            local changed
            changed, config.enable_no_falloff = imgui.checkbox("Remove Distance Falloff", config.enable_no_falloff)
        end
        
        imgui.separator()
        
        -- Debug Section
        if imgui.collapsing_header("Debug") then
            local changed
            changed, config.enable_logs = imgui.checkbox("Enable Logs", config.enable_logs)
            
            imgui.text("Stats:")
            imgui.text("  Action: " .. stats.action_changes)
            imgui.text("  Element: " .. stats.element_changes)
            imgui.text("  Status: " .. stats.status_changes)
            imgui.text("  Falloff: " .. stats.falloff_removes)
            
            if imgui.button("Reset Stats") then
                stats.action_changes = 0
                stats.element_changes = 0
                stats.status_changes = 0
                stats.falloff_removes = 0
            end
        end
    end
    
    imgui.end_window()
end)

log.info(TAG .. "v23 Loaded!")
