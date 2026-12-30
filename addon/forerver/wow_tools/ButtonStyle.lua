-- Forever 16001 button materials, colors and native appearance restoration.
local module = { editors = {}, configVersion = 0, paletteVersion = 0, states = {
    {key="normal", label="正常", getter="GetNormalTexture", setter="SetNormalTexture"},
    {key="pushed", label="按下", getter="GetPushedTexture", setter="SetPushedTexture"},
    {key="highlight", label="悬停", getter="GetHighlightTexture", setter="SetHighlightTexture"},
    {key="disabled", label="禁用", getter="GetDisabledTexture", setter="SetDisabledTexture"},
} }
WoWTools.buttonStyle = module
WoWTools.modules.button_style = module
module.borderStyles = {
    {key="native", label="原版"}, {key="thin", label="细边框"}, {key="none", label="无边框"},
}
local white = "Interface\\Buttons\\WHITE8X8"
local mediaPath = "Interface\\AddOns\\wow_tools\\Media\\"
local windowMasks = WoWTools.buttonWindowMasks
local defaults = {
    mode="blue", material="builtin:flat",
    colors={normal={.16,.16,.16,1}, pushed={.08,.08,.08,1},
        highlight={1,1,1,.18}, disabled={.3,.3,.3,.5}},
    border={style="native", color={.65,.65,.65,.8}},
}
local function UsesLoginArtwork(mode)
    return mode == "blue" or mode == "gray"
end
local palettes = {}
local function PaletteName(mode)
    return type(mode) == "string" and mode:match("^palette:(.+)$") or nil
end
local function CopyPalette(palette)
    return {base=palette.base, color={unpack(palette.color)}, saturation=palette.saturation}
end
local function TintColor(palette)
    local r,g,b = unpack(palette.color)
    local gray = .2126*r+.7152*g+.0722*b
    local saturation = palette.saturation
    return {gray+(r-gray)*saturation,gray+(g-gray)*saturation,gray+(b-gray)*saturation,1}
end
local function Copy(value)
    local border = value.border or defaults.border
    local result = {mode=value.mode or defaults.mode, material=value.material, colors={},
        border={style=border.style, color={unpack(border.color)}}}
    for _, state in ipairs(module.states) do result.colors[state.key] = {unpack(value.colors[state.key])} end
    return result
end
local current = Copy(defaults)
local materialPath = white
local records, recordOrder, excluded = {}, {}, setmetatable({}, {__mode="k"})
local seen = setmetatable({}, {__mode="k"})
local scanRoots, scanRequest, fullScan = {}, nil, nil
local shownRoots = {}
local snapshotCost = 0
local maxSnapshotChildren = 64
local maxWorkItems, workMilliseconds = debugprofilestop and 512 or 64, 1
local pendingRecords, retryRecords = {}, {}
local retryReady, retryFailed = false, false
local workerScheduled, applyRequested, applyStatus = false, false, nil
local ScheduleWork
local initialized, mediaLibrary = false, nil
local events = CreateFrame("Frame")
local reference = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
local closeReference = CreateFrame("Button", nil, UIParent, "UIPanelCloseButtonNoScripts")
local dialogReference = CreateFrame("Button", nil, UIParent, "StaticPopupButtonTemplate")
local windowReference = CreateFrame("Frame", nil, UIParent, "MaximizeMinimizeButtonFrameTemplate")
reference:Hide()
closeReference:Hide()
dialogReference:Hide()
windowReference:Hide()
excluded[reference] = true
excluded[closeReference] = true
excluded[dialogReference] = true
excluded[windowReference.MaximizeButton] = true
excluded[windowReference.MinimizeButton] = true
function module.Exclude(button) excluded[button] = true end
function module.GetConfig() return Copy(current) end
function module.GetPaletteNames()
    local names = {}
    for name in pairs(palettes) do names[#names+1] = name end
    table.sort(names)
    return names
end
function module.GetPaletteDraft()
    local name = PaletteName(current.mode)
    if palettes[name] then return CopyPalette(palettes[name]),name end
    local base = current.mode == "original" and "red" or "blue"
    return {base=base, color={1,1,1,1}, saturation=1}
end
-- Aura containers can pass a forbidden table to the CreateFrame hook.
-- Even looking up a method on it can fail before IsForbidden can be called.
local function Accessible(value)
    if issecretvalue and issecretvalue(value) then return false end
    if type(value) ~= "table" then return true end
    if canaccesstable then return canaccesstable(value) end
    return not (issecrettable and issecrettable(value))
end
local function Invoke(object, method, ...)
    local fn = object[method]
    if type(fn) == "function" then return fn(object, ...) end
end
local function Read(object, method, ...)
    if not Accessible(object) or not object then return nil end
    local ok, value = pcall(Invoke, object, method, ...)
    if not ok or not Accessible(value) then return nil end
    return value
end
local function Media()
    if not LibStub or type(LibStub.GetLibrary) ~= "function" then return nil end
    local ok, library = pcall(LibStub.GetLibrary, LibStub, "LibSharedMedia-3.0", true)
    if ok then return library end
end
function module.GetMaterials()
    local list = {
        {key="builtin:flat", label="纯色", path=white},
        {key="builtin:blizzard", label="Blizzard", path="Interface\\TargetingFrame\\UI-StatusBar"},
    }
    local library = Media()
    local textures = library and Read(library, "HashTable", "statusbar")
    if type(textures) == "table" then
        local shared = {}
        for name, path in pairs(textures) do
            if type(name) == "string" and (type(path) == "string" and path ~= "" or type(path) == "number") then
                shared[#shared+1] = {key="lsm:"..name, label=name, path=path}
            end
        end
        table.sort(shared, function(a,b) return a.label < b.label end)
        for _, entry in ipairs(shared) do list[#list+1] = entry end
    end
    return list
end
function module.ResolveMaterial(key)
    if key == "builtin:flat" then return white, "纯色", false end
    if key == "builtin:blizzard" then return "Interface\\TargetingFrame\\UI-StatusBar", "Blizzard", false end
    local name = key:gsub("^lsm:", "")
    local library = Media()
    local textures = library and Read(library,"HashTable","statusbar")
    local path = type(textures) == "table" and textures[name]
    if type(path) == "string" and path ~= "" or type(path) == "number" then return path,name,false end
    return white,name,true
end
local function ValidColor(color)
    if type(color) ~= "table" then return false end
    for index=1,4 do
        local channel = color[index]
        if type(channel) ~= "number" or not (channel >= 0 and channel <= 1) then return false end
    end
    return true
end
local function ValidPaletteName(name)
    return type(name) == "string" and #name > 0 and #name <= 96
        and not name:find("[%c|]") and name:match("%S")
end
local function ValidPalette(palette)
    return type(palette) == "table" and (palette.base == "blue" or palette.base == "red")
        and ValidColor(palette.color) and type(palette.saturation) == "number"
        and palette.saturation >= 0 and palette.saturation <= 1
end
local function Valid(value)
    if type(value) ~= "table" or type(value.material) ~= "string"
        or type(value.colors) ~= "table" then return false end
    local mode = value.mode
    if mode ~= nil and mode ~= "original" and mode ~= "custom"
        and not UsesLoginArtwork(mode) and not palettes[PaletteName(mode)] then return false end
    if value.material ~= "builtin:flat" and value.material ~= "builtin:blizzard"
        and not value.material:match("^lsm:.+") then return false end
    if #value.material > 256 or value.material:find("[%c]") then return false end
    for _, state in ipairs(module.states) do
        if not ValidColor(value.colors[state.key]) then return false end
    end
    local border = value.border
    return border == nil or type(border) == "table" and ValidColor(border.color)
        and (border.style == "native" or border.style == "thin" or border.style == "none")
end
local function Family(name)
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return false end
    name = name:lower()
    return name:find("redbutton",1,true) or name:find("uipanelbutton",1,true)
        or name:find("common-button",1,true) or name:find("ui-panel-button",1,true)
end
local nativeFiles, nativeAtlases = {}, {}
local closeFiles, closeAtlases = {}, {}
local windowFiles, windowAtlases = {}, {}
local function Sources(button)
    return {Read(button,"GetNormalTexture") or false, button.Left or false, button.Middle or false,
        button.Center or false, button.Right or false}
end
local function ReadReference(button, files, atlases, family)
    local sources = Sources(button)
    for _,state in ipairs(module.states) do sources[#sources+1] = Read(button,state.getter) or false end
    for _,texture in ipairs(sources) do
        local atlas,path = Read(texture,"GetAtlas"),Read(texture,"GetTexture")
        local file = Read(texture,"GetTextureFileID") or path
        if type(atlas) == "string" then atlases[atlas]=family or true
        elseif type(file) == "number" then files[file]=family or true end
    end
end
ReadReference(reference,nativeFiles,nativeAtlases)
ReadReference(closeReference,closeFiles,closeAtlases)
ReadReference(dialogReference,nativeFiles,nativeAtlases,"dialog")
ReadReference(windowReference.MaximizeButton,windowFiles,windowAtlases,"↗")
ReadReference(windowReference.MinimizeButton,windowFiles,windowAtlases,"↙")
local function IsDialog(texture)
    local atlas,path = Read(texture,"GetAtlas"),Read(texture,"GetTexture")
    return not atlas and (type(path) == "number" and nativeFiles[path] == "dialog"
        or type(path) == "string" and path:lower():find("ui-dialogbox-button-",1,true))
end
local function CloseFamily(name)
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return false end
    name = name:lower()
    return name:find("ui-panel-minimizebutton-",1,true)
        or name:match("^%d*%-?redbutton%-exit") or name:match("^common%-button%-close")
end
local function IsClose(button)
    local normal = Read(button,"GetNormalTexture")
    local atlas,path = Read(normal,"GetAtlas"),Read(normal,"GetTexture")
    return CloseFamily(button.atlasName) or CloseFamily(button.buttonArtKit)
        or CloseFamily(atlas) or CloseFamily(path) or closeAtlases[atlas]
        or not atlas and closeFiles[Read(normal,"GetTextureFileID") or path]
end
local function WindowFamily(name)
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return nil end
    name = name:lower()
    if name:match("^%d*%-?redbutton%-expand") or name:find("ui-panel-biggerbutton-",1,true) then return "↗" end
    if name:match("^%d*%-?redbutton%-condense") or name:find("ui-panel-smallerbutton-",1,true) then return "↙" end
end
local function WindowGlyph(button)
    local normal = Read(button,"GetNormalTexture")
    local atlas,path = Read(normal,"GetAtlas"),Read(normal,"GetTexture")
    local glyph = windowAtlases[atlas]
    if not atlas then glyph=windowFiles[Read(normal,"GetTextureFileID") or path] end
    return glyph or WindowFamily(atlas) or WindowFamily(path)
end
local function IsWindowControl(button)
    return IsClose(button) or WindowGlyph(button) ~= nil
end
local function Suitable(button)
    if IsWindowControl(button) then return true end
    local sliced = button.Left and button.Right
    if sliced and (Family(button.atlasName) or Family(button.buttonArtKit)) then return true end
    for _,texture in ipairs(Sources(button)) do
        local atlas,path = Read(texture,"GetAtlas"),Read(texture,"GetTexture")
        local panelFile = type(path) == "string" and path:lower():find("ui-panel-button",1,true)
        local nativeFile = type(path) == "number" and not atlas and nativeFiles[path]
        if sliced and Family(atlas) or panelFile or IsDialog(texture) or nativeAtlases[atlas] or nativeFile then return true end
    end
    return false
end
local function Finite(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value == value and math.abs(value) < math.huge
end
local atlasCache, screenPixel = {}, 1
local function RefreshMetrics()
    screenPixel = 1
    if type(GetPhysicalScreenSize) == "function" then
        local ok,_,height = pcall(GetPhysicalScreenSize)
        if ok and Finite(height) and height > 0 then screenPixel=768/height end
    end
end
RefreshMetrics()
local function Numbers(object, method, count)
    if not object or type(object[method]) ~= "function" then return nil end
    local result = {pcall(object[method],object)}
    if not result[1] then return nil end
    table.remove(result,1)
    for index=1,count do
        if not Finite(result[index]) then return nil end
    end
    return result
end
-- The blue login artwork is shared by both clients. Keep each button's own
-- texture regions and native state transitions.
local blueFiles = {
    normal = 235506, pushed = 235504, highlight = 235505, disabled = 131169,
}
local originalFiles = {
    [130828]={"normal",.625,.6875}, [130825]={"pushed",.625,.6875},
    [130826]={"highlight",.625,.6875}, [130824]={"disabled",.625,.6875},
    [130763]={"normal",1,.71875}, [130761]={"pushed",1,.71875},
    [130762]={"highlight",1,.71875}, [130760]={"disabled",1,.71875},
}
local fileStates = {up="normal", down="pushed", highlight="highlight", disabled="disabled"}
local blueSlices = {
    left={0,24/256,cap=24}, middle={24/256,123/256}, right={123/256,148/256,cap=25},
}
blueSlices.center = blueSlices.middle
local function BlueArtwork(atlas, file)
    if type(atlas) == "string" then
        local name = atlas:lower():gsub("^_", ""):gsub("%-c60$", "")
        local piece, suffix = name:match("^128%-redbutton%-(%a+)(.*)$")
        if not piece then piece, suffix = name:match("^128%-goldredbutton%-(%a+)(.*)$") end
        if piece == "highlight" and suffix == "" then return "highlight", 1, 1 end
        if piece == "up" and suffix == "" then return "normal", 1, 1 end
        if piece == "pressed" and suffix == "" then return "pushed", 1, 1 end
        if piece == "disable" and suffix == "" then return "disabled", 1, 1 end
        local slice = blueSlices[piece]
        if slice then
            if suffix == "" then return "normal", 1, 1, slice end
            if suffix == "-pressed" then return "pushed", 1, 1, slice end
            if suffix == "-disabled" then return "disabled", 1, 1, slice end
        end
    elseif type(file) == "number" then
        local info = originalFiles[file]
        if info then return unpack(info) end
    elseif type(file) == "string" then
        local name = file:lower():match("([^/\\]+)$")
        name = name and name:gsub("%.blp$", "")
        local panel = name and fileStates[name:match("^ui%-panel%-button%-(%a+)$")]
        if panel then return panel, .625, .6875 end
        local dialog = name and fileStates[name:match("^ui%-dialogbox%-button%-(%a+)$")]
        if dialog then return dialog, 1, .71875 end
    end
end
local function BlueSources(button)
    local textures = {}
    for _, key in ipairs({"Left","Middle","Center","Right"}) do
        if button[key] then textures[button[key]] = key:lower() end
    end
    for _, state in ipairs(module.states) do
        local texture = Read(button,state.getter)
        if texture and not textures[texture] then textures[texture] = true end
    end
    return textures
end
local function SuitableForBlue(button)
    if IsWindowControl(button) then return true end
    for texture in pairs(BlueSources(button)) do
        local atlas, file = Read(texture,"GetAtlas"), Read(texture,"GetTexture")
        local state = BlueArtwork(atlas,file) or BlueArtwork(atlas,Read(texture,"GetTextureFileID"))
        if state and state ~= "highlight" then return true end
    end
    return false
end
local function SameCoordinates(first, second)
    if not first or not second then return false end
    for index=1,8 do
        if math.abs(first[index]-second[index]) > .000001 then return false end
    end
    return true
end
local function AtlasCoordinates(atlas, coords)
    local info = C_Texture and C_Texture.GetAtlasInfo(atlas)
    if not info then return coords end
    local left, right, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    if not (Finite(left) and Finite(right) and Finite(top) and Finite(bottom))
        or right <= left or bottom <= top then return coords end
    for index=1,8,2 do
        if coords[index] < left-.000001 or coords[index] > right+.000001
            or coords[index+1] < top-.000001 or coords[index+1] > bottom+.000001 then return coords end
    end
    local normalized = {}
    for index=1,8,2 do
        normalized[index] = (coords[index]-left)/(right-left)
        normalized[index+1] = (coords[index+1]-top)/(bottom-top)
    end
    return normalized
end
local function UpdateDesaturation(texture, appearance, gray)
    if not gray and appearance.desaturation == nil then return end
    local desaturation = Read(texture,"GetDesaturation")
    if gray then
        if desaturation ~= nil and desaturation ~= 1 then
            appearance.desaturation = desaturation
            texture:SetDesaturation(1)
        end
    else
        if desaturation == 1 then texture:SetDesaturation(appearance.desaturation) end
        appearance.desaturation = nil
    end
end
local function AdjustBlueCap(button, texture, artwork, cap)
    local width, height = Read(button,"GetWidth"), Read(button,"GetHeight")
    local buttonScale, textureScale = Read(button,"GetEffectiveScale"), Read(texture,"GetEffectiveScale")
    local original = Read(texture,"GetWidth")
    if not (Finite(width) and Finite(height) and Finite(buttonScale) and Finite(textureScale) and Finite(original))
        or width <= 0 or height <= 0 or buttonScale <= 0 or textureScale <= 0 then return end
    -- The red atlas has uneven end caps, including an 82-unit right region in the game menu.
    -- Use the proportions of the 148x48 blue artwork and leave the center between the caps.
    local desired = math.min(height/48,width/(blueSlices.left.cap+blueSlices.right.cap))*cap*buttonScale/textureScale
    if original ~= artwork.appliedWidth then artwork.originalWidth = original end
    if original ~= desired then texture:SetWidth(desired) end
    artwork.appliedWidth = Read(texture,"GetWidth") or desired
end
local function RestoreBlueCap(texture, artwork)
    if artwork.originalWidth and Read(texture,"GetWidth") == artwork.appliedWidth then
        texture:SetWidth(artwork.originalWidth)
    end
end
local function LoginCoordinates(coords, state, width, height, slice)
    local y1 = state == "highlight" and .6875 or .75
    if slice then
        local left, right = slice[1], slice[2]
        return {left,0,left,y1,right,0,right,y1}
    end
    local x1 = state == "highlight" and .625 or 148/256
    local mapped = {}
    for index=1,8,2 do
        mapped[index] = x1*coords[index]/width
        mapped[index+1] = y1*coords[index+1]/height
    end
    return mapped
end
local function PaintLoginArtwork(record, enabled)
    if not record.blue and not enabled then return true end
    local saved = record.blue or {}
    record.blue = saved
    local sources = enabled and BlueSources(record.button) or {}
    for texture, previous in pairs(saved) do
        local atlas = Read(texture,"GetAtlas")
        local file = Read(texture,"GetTextureFileID") or Read(texture,"GetTexture")
        if not sources[texture] or atlas or file ~= previous.blue then
            if not atlas and file == previous.blue then
                if previous.atlas then texture:SetAtlas(previous.atlas) else texture:SetTexture(previous.file) end
                texture:SetTexCoord(unpack(previous.coords))
            elseif not atlas and SameCoordinates(Numbers(texture,"GetTexCoord",8),previous.applied) then
                texture:SetTexCoord(unpack(previous.coords))
            end
            if previous.tiled then texture:SetHorizTile(true) end
            RestoreBlueCap(texture,previous)
            saved[texture] = nil
        end
    end
    for texture, role in pairs(sources) do
        local atlas, file = Read(texture,"GetAtlas"), Read(texture,"GetTexture")
        local fileID = Read(texture,"GetTextureFileID") or file
        local previous = saved[texture]
        local isBlue = previous and not atlas and fileID == previous.blue
        if isBlue then atlas,file,fileID = previous.atlas,previous.file,previous.fileID end
        local state, width, height, slice = BlueArtwork(atlas,fileID)
        if not state and fileID ~= file then state,width,height,slice = BlueArtwork(atlas,file) end
        if state then
            local cap = atlas and slice and slice.cap
            if not atlas and width == .625 and state ~= "highlight" then slice = blueSlices[role] end
            local coords = Numbers(texture,"GetTexCoord",8)
            if coords and not (isBlue and SameCoordinates(coords,previous.applied)) then
                if atlas and not isBlue then coords = AtlasCoordinates(atlas,coords) end
                local mapped = LoginCoordinates(coords,state,width,height,slice)
                local tiled = previous and previous.tiled or Read(texture,"GetHorizTile") == true
                local artwork = previous or {}
                artwork.atlas,artwork.file,artwork.fileID = atlas,file or fileID,fileID
                artwork.coords,artwork.applied,artwork.blue,artwork.tiled = coords,mapped,blueFiles[state],tiled
                artwork.state = state
                saved[texture] = artwork
                if not isBlue and texture:SetTexture(blueFiles[state]) == false then return false end
                if tiled then texture:SetHorizTile(false) end
                texture:SetTexCoord(unpack(mapped))
            end
            local artwork = saved[texture]
            if artwork and cap then AdjustBlueCap(record.button,texture,artwork,cap) end
        end
    end
    return true
end
local function Rectangle(object, allowCollapsed)
    local rect = Numbers(object,"GetRect",4)
    local scale = Read(object,"GetEffectiveScale")
    if not rect or rect[3] <= 0 and not allowCollapsed or rect[4] <= 0
        or not Finite(scale) or scale <= 0 then return nil end
    return {left=rect[1]*scale, bottom=rect[2]*scale,
        right=(rect[1]+rect[3])*scale, top=(rect[2]+rect[4])*scale, scale=scale}
end
local function Union(bounds, rect)
    if not bounds then return rect end
    bounds.left, bounds.bottom = math.min(bounds.left,rect.left),math.min(bounds.bottom,rect.bottom)
    bounds.right, bounds.top = math.max(bounds.right,rect.right),math.max(bounds.top,rect.top)
    return bounds
end
local function SlicePosition(fraction, extent, sourceExtent, leading, trailing, scale)
    local factor = math.min(1,extent/math.max(.001,(leading+trailing)*scale))
    local start,finish = leading*scale*factor,extent-trailing*scale*factor
    local sourceStart,sourceFinish = leading/sourceExtent,1-trailing/sourceExtent
    if fraction <= sourceStart then return fraction*sourceExtent*scale*factor end
    if fraction >= sourceFinish then return extent-(1-fraction)*sourceExtent*scale*factor end
    return start+(fraction-sourceStart)*(finish-start)/(sourceFinish-sourceStart)
end
local function Crop(rect, coordinates, left, top, right, bottom, margins, sourceWidth, sourceHeight)
    local u0,v0,u1,v1 = coordinates[1],coordinates[2],coordinates[5],coordinates[4]
    if u0 == u1 or v0 == v1 then return nil end
    local x0,x1 = (left-u0)/(u1-u0),(right-u0)/(u1-u0)
    local y0,y1 = (top-v0)/(v1-v0),(bottom-v0)/(v1-v0)
    x0,x1 = math.max(0,math.min(x0,x1)),math.min(1,math.max(x0,x1))
    y0,y1 = math.max(0,math.min(y0,y1)),math.min(1,math.max(y0,y1))
    if x0 >= x1 or y0 >= y1 then return nil end
    local width,height = rect.right-rect.left,rect.top-rect.bottom
    local leftOffset,rightOffset,topOffset,bottomOffset = x0*width,x1*width,y0*height,y1*height
    if margins then
        local sampledWidth,sampledHeight = sourceWidth*math.abs(u1-u0),sourceHeight*math.abs(v1-v0)
        leftOffset=SlicePosition(x0,width,sampledWidth,margins[1],margins[3],rect.scale)
        rightOffset=SlicePosition(x1,width,sampledWidth,margins[1],margins[3],rect.scale)
        topOffset=SlicePosition(y0,height,sampledHeight,margins[2],margins[4],rect.scale)
        bottomOffset=SlicePosition(y1,height,sampledHeight,margins[2],margins[4],rect.scale)
    end
    return {left=rect.left+leftOffset, right=rect.left+rightOffset,
        bottom=rect.top-bottomOffset, top=rect.top-topOffset}
end
local function ArtworkData(texture)
    local atlas = Read(texture,"GetAtlas")
    local coordinates = Numbers(texture,"GetTexCoord",8)
    if not coordinates then return nil end
    local margins = Numbers(texture,"GetTextureSliceMargins",4)
    local info = atlas and atlasCache[atlas]
    if atlas and not info and C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
        local ok,value = pcall(C_Texture.GetAtlasInfo,atlas)
        if ok and type(value) == "table" then
            info = value
            atlasCache[atlas] = value
        end
    end
    -- Native ThreeSliceButtonMixin uses atlas-local coordinates for cropping.
    -- A complete sheet-coordinate rectangle is identified by its exact atlas bounds.
    if info and Finite(info.leftTexCoord) and Finite(info.rightTexCoord)
        and Finite(info.topTexCoord) and Finite(info.bottomTexCoord)
        and info.rightTexCoord > info.leftTexCoord and info.bottomTexCoord > info.topTexCoord
        and math.abs(math.min(coordinates[1],coordinates[5])-info.leftTexCoord) < .000001
        and math.abs(math.max(coordinates[1],coordinates[5])-info.rightTexCoord) < .000001
        and math.abs(math.min(coordinates[2],coordinates[4])-info.topTexCoord) < .000001
        and math.abs(math.max(coordinates[2],coordinates[4])-info.bottomTexCoord) < .000001 then
        for index=1,8,2 do
            coordinates[index] = (coordinates[index]-info.leftTexCoord)/(info.rightTexCoord-info.leftTexCoord)
            coordinates[index+1] = (coordinates[index+1]-info.topTexCoord)/(info.bottomTexCoord-info.topTexCoord)
        end
    end
    return {atlas=atlas, coordinates=coordinates, margins=margins, info=info, dialog=not atlas and IsDialog(texture)}
end
local function ArtworkRect(data, rect, square, role, interior)
    local coordinates,margins,info = data.coordinates,data.margins,data.info
    local width,height,padding
    if not data.atlas then
        -- Panel and dialog artwork occupy 80x22 and 128x23 inside 128x32 files.
        local dialog = not square and data.dialog
        width,height = square and 32 or 128,32
        local artworkWidth = square and 32 or dialog and 128 or 80
        local artworkHeight = square and 32 or dialog and 23 or 22
        padding = square and (interior and 8 or 6) or (interior and 4 or 2)
        local bottomPadding = padding
        if interior and not square then bottomPadding = dialog and 3 or 2 end
        return Crop(rect,coordinates,padding/width,padding/height,
            (artworkWidth-padding)/width,(artworkHeight-bottomPadding)/height,margins,width,height)
    end
    width,height = rect.right-rect.left,rect.top-rect.bottom
    if info and Finite(info.width) and Finite(info.height)
        and info.width > 0 and info.height > 0 then width,height=info.width,info.height end
    padding = height*(square and (interior and 3/24 or 1/24) or (interior and 1/8 or 1/16))
    local left = (role == "Right" or role == "Center" or role == "Middle") and 0 or padding/width
    local right = (role == "Left" or role == "Center" or role == "Middle") and 1 or 1-padding/width
    return Crop(rect,coordinates,left,padding/height,right,1-padding/height,margins,width,height)
end
local function Geometry(record, native, buttonRect)
    local button = record.button
    local active = Read(button,"GetButtonState") == "PUSHED" and "GetPushedTexture" or "GetNormalTexture"
    if Read(button,"IsEnabled") == false then active="GetDisabledTexture" end
    local activeTexture = Read(button,active) or Read(button,"GetNormalTexture")
    local textures, roles = {},{}
    for _,state in ipairs(module.states) do
        local texture = Read(button,state.getter)
        if texture then textures[texture]=true end
    end
    for _,key in ipairs({"Left","Middle","Center","Right"}) do
        local texture = button[key]
        if texture then textures[texture],roles[texture]=true,key end
    end
    local slice = button.NineSlice
    if slice and type(slice.GetRegions) == "function" then
        for _,texture in ipairs({slice:GetRegions()}) do
            if type(texture.SetTexture) == "function" then textures[texture],roles[texture]=true,"NineSlice" end
        end
    end
    local source = Read(button,"GetNormalTexture") or button.Left or activeTexture
    local atlas = Read(source,"GetAtlas")
    local square = record.symbol ~= nil
    local baseline = square and (atlas and 22 or 20) or (atlas and 28 or 18)
    if IsDialog(source) then baseline=21*19/23 end
    local outer,inner
    for texture in pairs(textures) do
        local stretch = roles[texture] == "Center" or roles[texture] == "Middle"
        local rect = Rectangle(texture,stretch)
        if not rect then return nil end
        -- Native three-slice buttons collapse their center when both end caps fill the width.
        if rect.right > rect.left then
            local nineSlice = roles[texture] == "NineSlice"
            local data = not nineSlice and ArtworkData(texture)
            if not nineSlice and not data then return nil end
            local artwork = nineSlice and rect or ArtworkRect(data,rect,square,roles[texture],false)
            if artwork then outer=Union(outer,artwork) end
            if texture == activeTexture or roles[texture] then
                local interior = nineSlice and rect or ArtworkRect(data,rect,square,roles[texture],true)
                if interior then inner=Union(inner,interior) end
            end
        end
    end
    if slice and slice.Center then inner=Rectangle(slice.Center) or inner end
    local bounds = native and inner or outer
    if not bounds then return nil end
    local scale = buttonRect.scale
    local pixel = screenPixel/scale
    -- Snap the shared rectangle in screen space, then return button-local offsets.
    local function Snap(value, origin) return math.floor(value/scale/pixel+.5)*pixel-origin/scale end
    local left,right = Snap(bounds.left,buttonRect.left),Snap(bounds.right,buttonRect.left)
    local bottom,top = Snap(bounds.bottom,buttonRect.bottom),Snap(bounds.top,buttonRect.bottom)
    if right <= left or top <= bottom then return nil end
    local thickness = math.max(pixel,math.floor((outer.top-outer.bottom)/scale/(baseline or 18)/pixel+.5)*pixel)
    thickness = math.min(thickness,(right-left)/8,(top-bottom)/8)
    return {left=left, right=right, bottom=bottom, top=top, thickness=thickness,
        pixel=pixel, textures=textures, buttonRect=buttonRect, native=native}
end
local function CreateCustomOverlay(record)
    local button = record.button
    record.alpha,record.appliedAlpha,record.masked,record.textures,record.colors = {},{},{},{},{}
    record.symbol = IsClose(button) and "×" or WindowGlyph(button)
    record.fill = CreateFrame("Button",nil,button)
    excluded[record.fill] = true
    record.fill:SetAllPoints(button)
    record.fill:EnableMouse(false)
    record.mask = record.fill:CreateMaskTexture(nil,"BACKGROUND")
    record.nativeMask = button:CreateMaskTexture(nil,"BACKGROUND")
    record.nativeMask:SetAllPoints(record.fill)
    -- Clear the interior rectangle while keeping the original artwork outside it.
    record.nativeMask:SetTexture(mediaPath.."ButtonNativeCutout.tga","CLAMPTOWHITE","CLAMPTOWHITE","NEAREST")
    record.border = record.fill:CreateTexture(nil,"OVERLAY")
    record.border:SetAllPoints(record.fill)
    record.border:SetTexture(mediaPath.."ButtonRoundBorder.tga")
    record.border:SetTextureSliceMargins(4,4,4,4)
    record.border:SetBlendMode("BLEND")
    record.border:Hide()
    for _, state in ipairs(module.states) do
        local texture = record.fill:CreateTexture(nil, state.key == "highlight" and "HIGHLIGHT" or "BACKGROUND")
        texture:SetAllPoints(record.fill)
        texture:AddMaskTexture(record.mask)
        record.fill[state.setter](record.fill,texture)
        texture:SetBlendMode("BLEND")
        record.textures[state.key] = texture
    end
    record.fill:Hide()
    if record.symbol then
        local overlay = CreateFrame("Frame",nil,button)
        overlay:SetAllPoints(button)
        overlay:EnableMouse(false)
        record.glyph = overlay:CreateFontString(nil,"OVERLAY","GameFontHighlightLarge")
        record.glyph:SetPoint("CENTER",record.fill,"CENTER",0,0)
        record.glyph:SetText(record.symbol)
        record.glyph:SetTextColor(1,1,1,1)
        record.glyph:Hide()
    end
end
local function Remember(record, texture, native)
    if not texture or type(texture.SetAlpha) ~= "function" then return end
    if record.alpha[texture] == nil then record.alpha[texture] = Read(texture,"GetAlpha") or 1 end
    if native and not record.masked[texture] then
        texture:AddMaskTexture(record.nativeMask)
        record.masked[texture] = true
    end
end
local function SameColor(first, second)
    return first and second and first[1] == second[1] and first[2] == second[2]
        and first[3] == second[3] and first[4] == second[4]
end
local windowBlue = {.44,.74,1,1}
local function AtlasWindowFill(atlas, file)
    local name = atlas:lower()
    local info = C_Texture and C_Texture.GetAtlasInfo(atlas)
    local effective = info and type(info.elementName) == "string" and info.elementName ~= ""
        and info.elementName:lower() or name
    local key = effective:gsub("%-2x$", ""):gsub("%-c60$", "")
    local entries = windowMasks.atlases[file]
    if entries and entries[key] then return entries[key] end
    entries = windowMasks.atlases[info and info.file]
    if entries and entries[key] then return entries[key] end
    if effective ~= key then
        entries = windowMasks.atlases[windowMasks.names[effective]]
        if entries and entries[key] then return entries[key] end
    end
    if info then
        local rawSize = type(info.rawSize) == "table" and info.rawSize
        local width,height = rawSize and rawSize.x or info.width,rawSize and rawSize.y or info.height
        if Finite(width) and Finite(height) then
            local match
            for _,variants in pairs(windowMasks.atlases) do
                local region = variants[key]
                if region and region[3] == width and region[4] == height then
                    if match then match=nil;break end
                    match=region
                end
            end
            if match then return match end
        end
    end
    entries = windowMasks.atlases[windowMasks.names[effective] or windowMasks.names[name]]
    return entries and entries[key]
end
local function WindowFillRegion(source)
    local file = Read(source,"GetTextureFileID")
    local atlas = Read(source,"GetAtlas")
    if type(atlas) == "string" and atlas ~= "" then return AtlasWindowFill(atlas,file) end
    if windowMasks.files[file] then return windowMasks.files[file] end
    local path = Read(source,"GetTexture")
    if type(path) == "number" then return windowMasks.files[path] end
    local name = type(path) == "string" and path:lower():match("([^/\\]+)$")
    return name and windowMasks.files[windowMasks.paths[name:gsub("%.blp$", "")]]
end
local function PaintWindowFill(record, mode, palette)
    local button, fill = record.button,record.windowFill
    local enabled = windowMasks and (palette or UsesLoginArtwork(mode)) and IsWindowControl(button)
        and Read(button,"IsEnabled") ~= false
    if not enabled then
        if fill then fill.layer:Hide() end
        return
    end
    local pushed = Read(button,"GetButtonState") == "PUSHED"
    local source = (pushed and Read(button,"GetPushedTexture")) or Read(button,"GetNormalTexture")
    local region = WindowFillRegion(source)
    if not region then
        if fill then fill.layer:Hide() end
        return
    end
    if not fill then
        local layer = button:CreateTexture(nil,"OVERLAY",nil,7)
        layer:Hide()
        layer:SetAllPoints(button)
        fill = {layer=layer}
        record.windowFill = fill
    end
    if not fill.loaded then
        if fill.layer:SetTexture(mediaPath.."ButtonWindowFill.tga") == false then return end
        fill.loaded = true
    end
    if region ~= fill.region then
        local x,y,w,h = unpack(region)
        fill.layer:SetTexCoord(x/windowMasks.width,(x+w)/windowMasks.width,
            y/windowMasks.height,(y+h)/windowMasks.height)
        fill.region = region
    end
    local tint = palette and palette.tint or (mode == "blue" and windowBlue)
    local color = Numbers(source,"GetVertexColor",4) or {1,1,1,1}
    if tint then
        for channel=1,3 do color[channel] = color[channel]*tint[channel] end
    end
    if not SameColor(color,fill.color) then
        fill.layer:SetVertexColor(unpack(color))
        fill.color = color
    end
    fill.layer:Show()
end
local function TintSources(record, mode, palette)
    local sources = {}
    local button = record.button
    if not palette and not UsesLoginArtwork(mode) then return sources end
    if IsWindowControl(button) then return sources end
    if mode == "gray" or palette then
        for texture in pairs(BlueSources(button)) do
            local artwork = record.blue and record.blue[texture]
            if artwork then
                sources[texture] = artwork.state
            else
                local atlas, file = Read(texture,"GetAtlas"), Read(texture,"GetTexture")
                sources[texture] = BlueArtwork(atlas,file) or BlueArtwork(atlas,Read(texture,"GetTextureFileID"))
            end
        end
    end
    return sources,palette and palette.tint
end
local function PaintTextureColors(record, mode, palette)
    local sources,tint = TintSources(record,mode,palette)
    if not next(sources) and not record.tintArtwork then return end
    local saved = record.tintArtwork or {}
    record.tintArtwork = saved
    for texture,artwork in pairs(saved) do
        if not sources[texture] then
            if SameColor(Numbers(texture,"GetVertexColor",4),artwork.applied) then
                texture:SetVertexColor(unpack(artwork.color))
            end
            UpdateDesaturation(texture,artwork,false)
            saved[texture] = nil
        end
    end
    for texture,state in pairs(sources) do
        local artwork = saved[texture] or {}
        saved[texture] = artwork
        UpdateDesaturation(texture,artwork,true)
        local color = Numbers(texture,"GetVertexColor",4)
        if color then
            local colorTint = state ~= "disabled" and tint or nil
            local unchanged = SameColor(color,artwork.applied)
            if not unchanged then artwork.color = color end
            if not unchanged or artwork.tint ~= colorTint then
                local r,g,b,a = unpack(artwork.color)
                if colorTint then r,g,b = r*colorTint[1],g*colorTint[2],b*colorTint[3] end
                texture:SetVertexColor(r,g,b,a)
                artwork.applied = Numbers(texture,"GetVertexColor",4) or {r,g,b,a}
                artwork.tint = colorTint
            end
        end
    end
end
local function CombatProtected(button)
    return InCombatLockdown() and Read(button,"IsProtected") ~= false
end
local function SyncState(record, value)
    if not record.active or value.mode ~= "custom" then return true end
    local button = record.button
    if CombatProtected(button) or Read(button,"IsForbidden") == true then return false end
    local level = math.max(0,(Read(button,"GetFrameLevel") or 1)-1)
    if record.level ~= level then
        record.fill:SetFrameLevel(level)
        record.level = level
    end
    local enabled = Read(button,"IsEnabled") ~= false
    if record.enabled ~= enabled then
        record.fill:SetEnabled(enabled)
        record.state, record.highlight = nil,nil
        if record.glyph then record.glyph:SetAlpha(enabled and 1 or .4) end
        record.enabled = enabled
    end
    if value.border.style == "thin" and (record.borderEnabled ~= enabled or not SameColor(record.borderColor,value.border.color)) then
        local color = value.border.color
        record.border:SetVertexColor(color[1],color[2],color[3],color[4]*(enabled and 1 or .4375))
        record.borderColor,record.borderEnabled = color,enabled
    end
    local state = Read(button,"GetButtonState") or "NORMAL"
    if record.state ~= state then
        record.fill:SetButtonState(state,true)
        record.state = state
    end
    local highlight = enabled and (record.hover or record.locked or Read(button,"IsMouseOver") == true) or false
    if record.highlight ~= highlight then
        if highlight then record.fill:LockHighlight() else record.fill:UnlockHighlight() end
        record.highlight = highlight
    end
    return true
end
local function Paint(record, value)
    local button = record.button
    if Read(button,"IsForbidden") == true then return false end
    local palette = record.previewPalette or palettes[PaletteName(value.mode)]
    local custom = value.mode == "custom" and not palette
    if not custom and record.active then
        record.fill:Hide()
        record.border:Hide()
        if record.glyph then record.glyph:Hide() end
        for texture in pairs(record.masked) do
            texture:RemoveMaskTexture(record.nativeMask)
            record.masked[texture] = nil
        end
        for texture, alpha in pairs(record.alpha) do texture:SetAlpha(alpha) end
        record.appliedAlpha = {}
        record.active = false
        record.fillShown,record.borderStyle = false,nil
        record.enabled,record.state,record.highlight,record.level = nil,nil,nil,nil
        record.layoutDirty = true
    end
    local mode = palette and "palette" or value.mode
    if not PaintLoginArtwork(record,UsesLoginArtwork(mode) or (palette and palette.base == "blue")) then return false end
    PaintTextureColors(record,mode,palette)
    PaintWindowFill(record,mode,palette)
    if not custom then return true end
    if not record.fill then CreateCustomOverlay(record) end
    local native = value.border.style == "native"
    local path = materialPath
    local buttonRect = Rectangle(button)
    if not buttonRect then return false end
    local previous = record.geometry or {}
    local previousRect = previous.buttonRect or {}
    local geometry = record.geometry
    if record.layoutDirty or not geometry or previous.native ~= native
        or previousRect.left ~= buttonRect.left or previousRect.right ~= buttonRect.right
        or previousRect.bottom ~= buttonRect.bottom or previousRect.top ~= buttonRect.top
        or previousRect.scale ~= buttonRect.scale then
        geometry = Geometry(record,native,buttonRect)
    end
    if not geometry then return false end
    record.active = true -- Restore partial mask or appearance changes after a failed apply.
    local changed = previous.left ~= geometry.left or previous.right ~= geometry.right
        or previous.bottom ~= geometry.bottom or previous.top ~= geometry.top
        or previous.thickness ~= geometry.thickness or previous.pixel ~= geometry.pixel or previous.native ~= native
    if changed then
        local surfaceScale = native and 1 or geometry.thickness
        record.fill:SetScale(surfaceScale)
        record.fill:ClearAllPoints()
        record.mask:ClearAllPoints()
        record.fill:SetPoint("TOPLEFT",button,"BOTTOMLEFT",geometry.left/surfaceScale,geometry.top/surfaceScale)
        record.fill:SetPoint("BOTTOMRIGHT",button,"BOTTOMLEFT",geometry.right/surfaceScale,geometry.bottom/surfaceScale)
        record.mask:SetAllPoints(record.fill)
        if native then
            record.mask:SetTexture(white,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE","NEAREST")
            record.mask:ClearTextureSlice()
        else
            record.mask:SetTexture(mediaPath.."ButtonRoundMask.tga","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            record.mask:SetTextureSliceMargins(4,4,4,4)
        end
        if record.glyph then
            local size = math.max(8,math.min(20,(geometry.top-geometry.bottom)*.7))
            if record.glyphSize ~= size then
                local font = Read(record.glyph,"GetFont")
                if font then
                    record.glyph:SetFont(font,size,"OUTLINE")
                    record.glyphSize = size
                end
            end
        end
    end
    for _, state in ipairs(module.states) do
        local texture = record.textures[state.key]
        if record.material ~= path then
            texture:SetTexture(path)
            texture:ClearTextureSlice()
            texture:SetTexCoord(0,1,0,1)
        end
        if not SameColor(record.colors[state.key],value.colors[state.key]) then
            texture:SetVertexColor(unpack(value.colors[state.key]))
            record.colors[state.key] = value.colors[state.key]
        end
    end
    if not record.fillShown then
        record.fill:Show()
        if record.glyph then record.glyph:Show() end
        record.fillShown = true
    end
    if record.borderStyle ~= value.border.style then
        if value.border.style == "thin" then
            record.border:Show()
        else record.border:Hide() end
        record.borderStyle = value.border.style
    end
    -- Native clients may replace state textures when showing or updating a button.
    for texture in pairs(geometry.textures) do
        Remember(record,texture,native)
        local alpha = native and record.alpha[texture] or 0
        if record.appliedAlpha[texture] ~= alpha or record.refreshNative and Read(texture,"GetAlpha") ~= alpha then
            texture:SetAlpha(alpha)
            record.appliedAlpha[texture] = alpha
        end
    end
    if not SyncState(record,value) then return false end
    record.material,record.geometry = path,geometry
    record.layoutDirty,record.refreshNative,record.deferred = false,false,false
    return true
end
local function Retry(record)
    record.layoutDirty,record.refreshNative = true,true
    -- Outside combat, retry at the next normal update of this button.
    if InCombatLockdown() and not retryRecords[record] then
        retryRecords[record] = true
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end
local function TryPaint(record)
    pendingRecords[record] = nil
    if not Accessible(record.button) or Read(record.button,"IsVisible") == false then
        record.deferred = true
        retryRecords[record] = nil
        return true
    end
    if CombatProtected(record.button) then
        Retry(record)
        return false
    end
    local ok,result = pcall(Paint,record,current)
    if ok and result then
        retryRecords[record] = nil
        record.deferred = false
        return true
    end
    Retry(record)
    return false
end
local function QueueRecord(record)
    if not initialized or current.mode == "original" and not record.active and not record.previewPalette
        and not next(record.blue or {}) and not next(record.tintArtwork or {})
        and not Read(record.windowFill and record.windowFill.layer,"IsShown") then return end
    record.layoutDirty,record.refreshNative = true,true
    pendingRecords[record] = true
    ScheduleWork()
end
local function Watch(record)
    local button = record.button
    local function Update(stateOnly)
        if not initialized then return end
        local ok,result = pcall(SyncState,record,current)
        if not ok or not result then
            Retry(record)
        end
        if not stateOnly then QueueRecord(record) end
    end
    local handlers = {
        OnEnter=function() record.hover=true;Update(true) end,
        OnLeave=function() record.hover=false;Update(true) end,
        OnHide=function()
            record.hover,record.layoutDirty = false,true
            pendingRecords[record],retryRecords[record] = nil,nil
            Update(true)
        end,
    }
    if type(button.HookScript) == "function" then
        for _, event in ipairs({"OnShow","OnSizeChanged","OnEnable","OnDisable","OnMouseDown","OnMouseUp"}) do
            handlers[event] = function() Update(false) end
        end
        for event,callback in pairs(handlers) do button:HookScript(event,callback) end
    end
    if hooksecurefunc then
        if type(button.SetScript) == "function" and type(button.HookScript) == "function" then
            -- Pooled menu buttons replace scripts on reuse, clearing their script hooks.
            pcall(hooksecurefunc,button,"SetScript",function(_,event)
                local callback = handlers[event]
                if callback then button:HookScript(event,callback) end
            end)
        end
        for _,state in ipairs(module.states) do
            if type(button[state.setter]) == "function" then
                pcall(hooksecurefunc,button,state.setter,function() Update(false) end)
            end
        end
        if type(button.UpdateButton) == "function" then
            pcall(hooksecurefunc,button,"UpdateButton",function() Update(false) end)
        end
        for _, method in ipairs({"SetButtonState","SetScale","SetNormalAtlas","SetPushedAtlas","SetHighlightAtlas","SetDisabledAtlas"}) do
            if type(button[method]) == "function" then pcall(hooksecurefunc,button,method,function() Update(false) end) end
        end
        if type(button.SetFrameLevel) == "function" then
            pcall(hooksecurefunc,button,"SetFrameLevel",function() Update(true) end)
        end
        if type(button.LockHighlight) == "function" then
            pcall(hooksecurefunc,button,"LockHighlight",function() record.locked=true;Update(true) end)
            pcall(hooksecurefunc,button,"UnlockHighlight",function() record.locked=false;Update(true) end)
        end
    end
end
local function Track(button)
    if records[button] or excluded[button] or Read(button,"IsObjectType","Button") ~= true
        or Read(button,"IsForbidden") == true then return end
    local suitable = (UsesLoginArtwork(current.mode) or palettes[PaletteName(current.mode)]) and SuitableForBlue or Suitable
    if not suitable(button) then return end
    local record = {button=button,layoutDirty=true}
    records[button] = record
    recordOrder[#recordOrder+1] = record
    Watch(record)
    return record
end
function module.ApplyPreview(button, palette)
    excluded[button] = true
    local record = module.previews[button]
    if not record then
        record={button=button,layoutDirty=true}
        module.previews[button]=record
        Watch(record)
    end
    record.previewPalette = palette and {base=palette.base,tint=TintColor(palette)} or nil
    return TryPaint(record)
end
module.previews = {}
local function RequestScan(recheck)
    if current.mode == "original" or type(EnumerateFrames) ~= "function" then return end
    scanRequest = recheck and "all" or scanRequest or "new"
    ScheduleWork()
end
local function BeginFullScan()
    ReadReference(reference,nativeFiles,nativeAtlases)
    ReadReference(closeReference,closeFiles,closeAtlases)
    ReadReference(dialogReference,nativeFiles,nativeAtlases,"dialog")
    ReadReference(windowReference.MaximizeButton,windowFiles,windowAtlases,"↗")
    ReadReference(windowReference.MinimizeButton,windowFiles,windowAtlases,"↙")
    fullScan = { frame = EnumerateFrames(), recheck = scanRequest == "all" }
    scanRequest = nil
end
local function Discover(frame)
    seen[frame] = true
    local record = Track(frame)
    if record then
        record.refreshNative = true
        pendingRecords[record] = true
    end
end
local function QueueChildren(parent, visibleOnly)
    if not Accessible(parent) or Read(parent,"IsForbidden") == true then return true end
    local count = Read(parent,"GetNumChildren")
    if not Finite(count) then return false end
    if count == 0 then return true end
    if visibleOnly then
        -- Never snapshot UIParent or a large anonymous pool on the panel path.
        if parent == UIParent or count > 256 then return false end
    else
        if snapshotCost + count > maxSnapshotChildren then return false end
        snapshotCost = snapshotCost + count
    end
    local ok, children = pcall(function() return {parent:GetChildren()} end)
    if not ok then return false end
    for _, child in ipairs(children) do
        if Accessible(child) then
            if visibleOnly then
                shownRoots[child] = true
            elseif not seen[child] and scanRoots[child] == nil then
                scanRoots[child] = false
            end
        end
    end
    return true
end
local function QueueShown(frame)
    if current.mode == "original" or not Accessible(frame) then return end
    if type(frame) ~= "table" or frame == UIParent then return end
    -- Once discovery has caught up, the buttons' own OnShow hooks suffice.
    if seen[frame] and not (scanRequest or fullScan or next(scanRoots)) then return end
    shownRoots[frame] = true
    ScheduleWork()
end
local function BeginApply()
    applyRequested = false
    local path,_,missing = module.ResolveMaterial(current.material)
    materialPath = path
    applyStatus = { index=1, last=#recordOrder, applied=0, failed=0, deferred=0, outcomes={}, missing=missing }
    if current.mode == "original" then
        shownRoots, scanRoots, scanRequest, fullScan = {}, {}, nil, nil
    end
end
local function FinishApply(result)
    local status = {
        original="已使用原版红色按钮",
        blue="已使用原版蓝色按钮",
        gray="已使用灰色按钮",
        custom="已应用 "..result.applied.." 个按钮",
    }
    local message = status[current.mode] or ("已使用配色「"..(PaletteName(current.mode) or "").."」")
    module.lastStatus = message..(result.failed>0 and ("，"..result.failed.." 个暂未更新。") or "。")
    if result.deferred > 0 then module.lastStatus=module.lastStatus.." "..result.deferred.." 个隐藏按钮将在显示时更新。" end
    if result.missing and current.mode == "custom" then module.lastStatus=module.lastStatus.." 材质尚未加载，暂用纯色。" end
    if module.RefreshSettings then module.RefreshSettings() end
end
local function RequestApply(discover)
    applyRequested = true
    if discover then RequestScan(true) end
    module.lastStatus = "正在更新按钮。"
    ScheduleWork()
    return module.lastStatus
end
local function StoreConfig(desired)
    local discover = desired.mode ~= current.mode
    current = desired
    module.configVersion = module.configVersion+1
    if type(wowDetectorDB) ~= "table" then wowDetectorDB = {} end
    wowDetectorDB.buttonStyle = Copy(current)
    return true,RequestApply(discover)
end
function module.SavePalette(name, palette)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$")
    if not ValidPaletteName(name) then return false,"请输入有效的配色名称。" end
    if not ValidPalette(palette) then return false,"配色无效。" end
    local mode = "palette:"..name
    if palettes[name] and current.mode ~= mode then
        return false,"名称已存在，请先在样式中选择该配色，或使用新名称。"
    end
    if type(wowDetectorDB) ~= "table" then wowDetectorDB = {} end
    if type(wowDetectorDB.buttonStylePalettes) ~= "table" then wowDetectorDB.buttonStylePalettes = {} end
    palettes[name] = CopyPalette(palette)
    palettes[name].tint = TintColor(palette)
    wowDetectorDB.buttonStylePalettes[name] = CopyPalette(palette)
    module.paletteVersion = module.paletteVersion+1
    local desired = Copy(current)
    desired.mode = mode
    return StoreConfig(desired)
end
function module.Save(value)
    if not Valid(value) then return false,"按钮材质、颜色或边框无效。" end
    local desired = Copy(value)
    local same = desired.mode == current.mode and desired.material == current.material
        and desired.border.style == current.border.style and SameColor(desired.border.color,current.border.color)
    for _,state in ipairs(module.states) do
        same = same and SameColor(desired.colors[state.key],current.colors[state.key])
    end
    if same then return true,module.lastStatus end
    return StoreConfig(desired)
end
function module.Reset()
    if module.CloseColorPicker then module.CloseColorPicker() end
    local discover = current.mode ~= defaults.mode
    current = Copy(defaults)
    module.configVersion = module.configVersion+1
    if type(wowDetectorDB) == "table" then wowDetectorDB.buttonStyle = nil end
    RequestApply(discover)
end
local function QueueScan(name, parent)
    if not initialized or current.mode == "original" then return end
    if issecretvalue and (issecretvalue(name) or issecretvalue(parent)) then return end
    local root = type(name) == "string" and _G[name]
    if type(parent) == "string" then parent = _G[parent] end
    if not Accessible(root) or not Accessible(parent) then return end
    if root then
        scanRoots[root] = true
        ScheduleWork()
    else
        -- Capture small anonymous roots before their callers can reparent them.
        if snapshotCost >= maxSnapshotChildren and scanRequest then return end
        if not QueueChildren(parent) then
            if not scanRequest then RequestScan(false) end
        elseif next(scanRoots) then ScheduleWork() end
    end
end
local function PaintPending(record)
    local success = TryPaint(record)
    if applyStatus then
        local key = not success and "failed" or record.deferred and "deferred" or "applied"
        local previous = applyStatus.outcomes[record]
        if key ~= previous then
            if previous then applyStatus[previous] = applyStatus[previous] - 1 end
            applyStatus.outcomes[record] = key
            applyStatus[key] = applyStatus[key] + 1
        end
    end
    return success
end
local function StepWork()
    -- A just-shown panel must not wait behind a login scan or a theme change.
    local record = next(pendingRecords)
    if record then
        PaintPending(record)
        return true
    end
    local panel = next(shownRoots)
    if panel then
        shownRoots[panel] = nil
        if Read(panel,"IsForbidden") ~= true and Read(panel,"IsVisible") == true then
            if not records[panel] then Discover(panel) end
            QueueChildren(panel,true)
        end
        return true
    end
    if retryReady then
        if InCombatLockdown() then
            retryReady = false
            if next(retryRecords) then events:RegisterEvent("PLAYER_REGEN_ENABLED") end
        else
            record = next(retryRecords)
            if record then
                retryRecords[record] = nil
                if not PaintPending(record) then retryFailed = true end
                return true
            end
            retryReady = false
            if not applyStatus then
                module.lastStatus = retryFailed and "部分按钮暂未更新。" or "脱战后的待更新按钮已处理。"
                if module.RefreshSettings then module.RefreshSettings() end
            end
        end
    end
    if applyStatus and applyStatus.index <= applyStatus.last then
        record = recordOrder[applyStatus.index]
        applyStatus.index = applyStatus.index + 1
        if not applyStatus.outcomes[record] then PaintPending(record) end
        return true
    end
    local frame, force = next(scanRoots)
    if frame then
        scanRoots[frame] = nil
        if Accessible(frame) and (force or not seen[frame]) and Read(frame,"IsForbidden") ~= true then
            Discover(frame)
            if not QueueChildren(frame) then RequestScan(false) end
        end
        return true
    end
    if not fullScan and scanRequest then BeginFullScan() end
    if fullScan then
        frame = fullScan.frame
        if frame then
            if Accessible(frame) and (fullScan.recheck or not seen[frame]) then Discover(frame) end
            fullScan.frame = EnumerateFrames(frame)
        else
            fullScan = nil
        end
        return true
    end
    return false
end
local function UpdateWork()
    -- Discovery and repainting share one frame budget, including combat retries.
    local deadline = debugprofilestop and debugprofilestop() + workMilliseconds
    snapshotCost = 0
    if applyRequested then BeginApply() end
    for _ = 1, maxWorkItems do
        if not StepWork() then
            events:SetScript("OnUpdate",nil)
            workerScheduled = false
            if not next(retryRecords) then events:UnregisterEvent("PLAYER_REGEN_ENABLED") end
            local result = applyStatus
            applyStatus = nil
            if result then FinishApply(result) end
            return
        end
        if deadline and debugprofilestop() >= deadline then return end
    end
end
ScheduleWork = function()
    if workerScheduled then return end
    workerScheduled = true
    events:SetScript("OnUpdate",UpdateWork)
end
local function WatchMedia()
    local library = Media()
    if library and library ~= mediaLibrary and type(library.RegisterCallback) == "function" then
        mediaLibrary = library
        pcall(library.RegisterCallback,module,"LibSharedMedia_Registered",function(_,kind,name)
            if kind == "statusbar" and current.material == "lsm:"..tostring(name) then RequestApply(false) end
        end)
    end
end
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent",function(_,event,name)
    if event == "ADDON_LOADED" and name == "wow_tools" then
        local storedPalettes = type(wowDetectorDB) == "table" and wowDetectorDB.buttonStylePalettes
        if type(storedPalettes) == "table" then
            for name,palette in pairs(storedPalettes) do
                if ValidPaletteName(name) and ValidPalette(palette) then
                    palettes[name] = CopyPalette(palette)
                    palettes[name].tint = TintColor(palette)
                end
            end
        end
        module.paletteVersion = module.paletteVersion+1
        local saved = type(wowDetectorDB) == "table" and wowDetectorDB.buttonStyle
        current = Valid(saved) and Copy(saved) or Copy(defaults)
        module.configVersion = module.configVersion+1
        initialized = true
        if type(hooksecurefunc) == "function" then
            if type(ShowUIPanel) == "function" then hooksecurefunc("ShowUIPanel",QueueShown) end
            if type(UIPanelButton_OnShow) == "function" then hooksecurefunc("UIPanelButton_OnShow",QueueShown) end
            if type(StaticPopup_Show) == "function" and type(StaticPopup_ForEachShownDialog) == "function" then
                hooksecurefunc("StaticPopup_Show",function()
                    if current.mode ~= "original" then StaticPopup_ForEachShownDialog(QueueShown) end
                end)
            end
            hooksecurefunc("CreateFrame",function(_,name,parent,templates)
                -- XML templates can create close buttons without a separate Lua CreateFrame call.
                if type(templates) == "string" then QueueScan(name,parent) end
            end)
        end
        WatchMedia()
        RequestApply(true)
        return
    end
    if not initialized then return end
    if event == "PLAYER_REGEN_ENABLED" then
        events:UnregisterEvent(event)
        if next(retryRecords) then
            retryReady,retryFailed = true,false
            ScheduleWork()
        end
        return
    end
    if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        RefreshMetrics()
        for _,record in pairs(records) do record.layoutDirty=true end
        for _,record in pairs(module.previews) do QueueRecord(record) end
        RequestApply(false)
        return
    end
    WatchMedia()
    local path = module.ResolveMaterial(current.material)
    if path ~= materialPath then RequestApply(false) end
    if event == "PLAYER_ENTERING_WORLD" then events:UnregisterEvent(event) end
    RequestScan(false)
end)
