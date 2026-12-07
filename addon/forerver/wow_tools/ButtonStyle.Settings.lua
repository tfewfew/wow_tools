-- Forever 16001 material list, RGBA swatches and live button preview.
local module = WoWTools.buttonStyle
module.settingsHeight = 600
local modes = {
    {key="original", label="红色"},
    {key="blue", label="蓝色"},
    {key="gray", label="灰色"},
    {key="custom", label="自定义"},
}
local popup, pickerSession
local pickerGeneration=0
local hookedPickers=setmetatable({}, {__mode="k"})
local function Button(parent,text,width,height)
    local button=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    button:SetSize(width,height)
    button:SetText(text)
    return button
end
local function Label(parent,text,x,y)
    local label=parent:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
    label:SetPoint("TOPLEFT",x,y)
    label:SetText(text)
    return label
end
local function ColorTarget(value,key,editor)
    if key=="palette" then return editor.paletteDraft,"color" end
    if key=="border" then return value.border,"color" end
    return value.colors,key
end
function module.RefreshSettings()
    local value=module.GetConfig()
    local path,name,missing=module.ResolveMaterial(value.material)
    for _,editor in ipairs(module.editors) do
        if editor.parent:IsVisible() then
            if editor.configVersion~=module.configVersion or editor.path~=path or editor.missing~=missing then
                if editor.selectedMode~=value.mode or editor.paletteVersion~=module.paletteVersion then
                    editor.modeDropdown:GenerateMenu()
                    editor.selectedMode=value.mode
                    editor.paletteVersion=module.paletteVersion
                end
                local custom=value.mode=="custom"
                editor.material:SetEnabled(custom)
                editor.material:SetText(name..(missing and "（未加载）" or "").."  ▾")
                editor.sample:SetTexture(path)
                for _,state in ipairs(module.states) do
                    editor.swatches[state.key]:SetEnabled(custom)
                    editor.swatches[state.key].color:SetColorTexture(unpack(value.colors[state.key]))
                end
                for index,style in ipairs(module.borderStyles) do
                    editor.borderOptions[style.key]:SetEnabled(custom)
                    if style.key==value.border.style then editor.borderGroup:SelectAtIndex(index) end
                end
                editor.borderColor.color:SetColorTexture(unpack(value.border.color))
                editor.borderColor:SetEnabled(custom and value.border.style=="thin")
                module.ApplyPreview(editor.preview)
                module.ApplyPreview(editor.disabled)
                module.ApplyPreview(editor.closePreview)
                editor.configVersion,editor.path,editor.missing=module.configVersion,path,missing
            end
            local status=module.lastStatus or "样式切换后立即应用并保存。"
            if editor.statusText~=status then
                editor.status:SetText(status)
                editor.statusText=status
            end
        end
    end
end
function module.CloseColorPicker()
    pickerGeneration=pickerGeneration+1
    local session=pickerSession
    pickerSession=nil
    if session and ColorPickerFrame then ColorPickerFrame:Hide() end
end
local function SetPickedColor(editor,key,color)
    local value=module.GetConfig()
    local colors,field=ColorTarget(value,key,editor)
    colors[field]=color
    if key=="palette" then
        editor.RefreshPalette()
    else
        local ok,message=module.Save(value)
        if not ok then editor.status:SetText(message) end
    end
end
local function OpenPicker(editor,key)
    module.CloseColorPicker()
    if not ColorPickerFrame then
        local load=C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if load then pcall(load,"Blizzard_ColorPicker") end
    end
    local picker=ColorPickerFrame
    if not picker then
        local status=key=="palette" and editor.paletteStatus or editor.status
        status:SetText("颜色选择器尚未加载。")
        return
    end
    picker:Hide()
    local hasOpacity=key~="palette"
    local colors,field=ColorTarget(module.GetConfig(),key,editor)
    local session={editor=editor,key=key,before=colors[field],generation=pickerGeneration}
    pickerSession=session
    if not hookedPickers[picker] and type(picker.HookScript)=="function" then
        hookedPickers[picker]=true
        picker:HookScript("OnHide",function() pickerSession=nil end)
    end
    local modern=type(picker.SetupColorPickerAndShow)=="function"
    local function Changed()
        if pickerSession~=session then return end
        local r,g,b=picker:GetColorRGB()
        local alpha=1
        if hasOpacity then
            if modern then alpha=picker:GetColorAlpha()
            elseif OpacitySliderFrame then alpha=1-OpacitySliderFrame:GetValue()
            else alpha=session.before[4] end
        end
        SetPickedColor(editor,key,{r,g,b,alpha})
    end
    local function Cancel()
        if pickerGeneration~=session.generation then return end
        pickerGeneration=pickerGeneration+1
        pickerSession=nil
        SetPickedColor(editor,key,{unpack(session.before)})
    end
    local color=session.before
    if modern then
        picker:SetupColorPickerAndShow({r=color[1],g=color[2],b=color[3],opacity=color[4],
            hasOpacity=hasOpacity,swatchFunc=Changed,opacityFunc=Changed,cancelFunc=Cancel})
    else
        picker.hasOpacity=hasOpacity
        picker.opacity=1-color[4]
        picker.func=Changed
        picker.opacityFunc=Changed
        picker.cancelFunc=Cancel
        picker.previousValues={unpack(color)}
        picker:SetColorRGB(color[1],color[2],color[3])
        picker:Show()
    end
end
local function Swatch(parent,editor,key,y)
    local swatch=Button(parent,"选择颜色",144,28)
    swatch:SetPoint("TOPLEFT",82,y)
    for tile=0,7 do
        local texture=swatch:CreateTexture(nil,"BORDER")
        local tone=tile%2==math.floor(tile/4)%2 and .25 or .75
        texture:SetColorTexture(tone,tone,tone,1)
        texture:SetPoint("TOPLEFT",6+(tile%4)*6,-6-math.floor(tile/4)*8)
        texture:SetSize(6,8)
    end
    swatch.color=swatch:CreateTexture(nil,"OVERLAY")
    swatch.color:SetPoint("TOPLEFT",6,-6)
    swatch.color:SetSize(24,16)
    swatch:SetScript("OnClick",function() OpenPicker(editor,key) end)
    return swatch
end
local function BuildPopup()
    local frame=CreateFrame("Frame","WoWToolsButtonMaterialMenu",UIParent)
    frame:SetSize(390,292)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    local background=frame:CreateTexture(nil,"BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(.04,.04,.04,1)
    frame.search=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
    Label(frame,"搜索",12,-16)
    frame.search:SetSize(260,24)
    frame.search:SetPoint("TOPLEFT",52,-10)
    frame.search:SetAutoFocus(false)
    frame.search:SetScript("OnEscapePressed",function() frame:Hide() end)
    local close=Button(frame,"×",28,24)
    close:SetPoint("TOPRIGHT",-10,-10)
    close:SetScript("OnClick",function() frame:Hide() end)
    frame.rows={}
    frame.offset=0
    function frame:Refresh()
        local query=self.search:GetText():lower()
        local all=module.GetMaterials()
        local filtered={}
        for _,entry in ipairs(all) do
            if query=="" or entry.label:lower():find(query,1,true) then filtered[#filtered+1]=entry end
        end
        self.offset=math.max(0,math.min(self.offset,math.max(0,#filtered-8)))
        for index,row in ipairs(self.rows) do
            local entry=filtered[self.offset+index]
            row.entry=entry
            if entry then
                row.label:SetText(entry.label)
                row.sample:SetTexture(entry.path)
                row:Show()
            else row:Hide() end
        end
        self.footer:SetText(#filtered.." 项材质 · 滚轮浏览")
    end
    for index=1,8 do
        local row=CreateFrame("Button",nil,frame)
        module.Exclude(row)
        row:SetSize(366,26)
        row:SetPoint("TOPLEFT",12,-40-(index-1)*27)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        row.label=Label(row,"",4,-5)
        row.label:SetWidth(190)
        row.label:SetJustifyH("LEFT")
        if row.label.SetWordWrap then row.label:SetWordWrap(false) end
        row.sample=row:CreateTexture(nil,"ARTWORK")
        row.sample:SetPoint("TOPRIGHT",-4,-5)
        row.sample:SetSize(154,16)
        row:SetScript("OnClick",function(self)
            local value=module.GetConfig()
            value.material=self.entry.key
            local ok,message=module.Save(value)
            if not ok then frame.editor.status:SetText(message) end
            frame:Hide()
        end)
        frame.rows[index]=row
    end
    frame.footer=Label(frame,"",12,-267)
    frame.search:SetScript("OnTextChanged",function() frame.offset=0;frame:Refresh() end)
    frame:SetScript("OnMouseWheel",function(self,delta) self.offset=self.offset-delta;self:Refresh() end)
    frame:Hide()
    UISpecialFrames[#UISpecialFrames+1]="WoWToolsButtonMaterialMenu"
    return frame
end
local function ClosePalette(editor)
    if not editor.paletteFrame or not editor.paletteFrame:IsShown() then return end
    module.CloseColorPicker()
    editor.baseDropdown:CloseMenu()
    editor.paletteFrame:Hide()
    editor.options:Show()
    editor.paletteToggle:SetText("原版调色")
end
local function BuildPaletteEditor(editor)
    local panel=CreateFrame("Frame",nil,editor.parent)
    panel:SetPoint("TOPLEFT",0,-80)
    panel:SetPoint("TOPRIGHT",0,-80)
    panel:SetHeight(254)
    editor.paletteFrame=panel

    Label(panel,"底图",8,-12)
    local base=CreateFrame("DropdownButton",nil,panel,"WowStyle1DropdownTemplate")
    module.Exclude(base)
    base:SetPoint("TOPLEFT",82,-4)
    base:SetSize(278,26)
    editor.baseDropdown=base
    base:SetupMenu(function(_,root)
        for _,option in ipairs({{key="red",label="红色原版"},{key="blue",label="蓝色原版"}}) do
            local key=option.key
            root:CreateRadio(option.label,function()
                return editor.paletteDraft.base==key
            end,function()
                editor.paletteDraft.base=key
                editor.RefreshPalette()
            end)
        end
    end)

    Label(panel,"颜色",8,-55)
    local swatch=Swatch(panel,editor,"palette",-48)
    Label(panel,"饱和度",8,-98)
    local slider=CreateFrame("Slider",nil,panel,"MinimalSliderTemplate")
    slider:SetPoint("TOPLEFT",82,-92)
    slider:SetHeight(18)
    slider:SetMinMaxValues(0,100)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    editor.paletteSlider=slider
    local percent=panel:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
    percent:SetPoint("LEFT",slider,"RIGHT",10,0)

    Label(panel,"预览",8,-141)
    local preview=Button(panel,"按钮预览",210,28)
    module.Exclude(preview)
    preview:SetPoint("TOPLEFT",82,-134)
    function editor.RefreshPalette()
        local draft=editor.paletteDraft
        swatch.color:SetColorTexture(unpack(draft.color))
        percent:SetText(math.floor(draft.saturation*100+.5).."%")
        module.ApplyPreview(preview,draft)
    end
    slider:SetScript("OnValueChanged",function(_,value)
        editor.paletteDraft.saturation=value/100
        editor.RefreshPalette()
    end)

    Label(panel,"名称",8,-186)
    local name=CreateFrame("EditBox",nil,panel,"InputBoxTemplate")
    name:SetPoint("TOPLEFT",82,-178)
    name:SetHeight(26)
    name:SetAutoFocus(false)
    name:SetMaxLetters(24)
    name:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    editor.paletteName=name
    local save=Button(panel,"保存配色",96,26)
    save:SetPoint("TOPRIGHT",-16,-178)
    editor.paletteStatus=Label(panel,"",8,-222)
    local function SavePalette()
        local ok,message=module.SavePalette(name:GetText(),editor.paletteDraft)
        if ok then ClosePalette(editor) else editor.paletteStatus:SetText(message) end
    end
    save:SetScript("OnClick",SavePalette)
    name:SetScript("OnEnterPressed",SavePalette)

    local function Layout()
        local width=math.max(420,panel:GetWidth())
        base:SetWidth(width-100)
        swatch:SetWidth(width-100)
        slider:SetWidth(width-150)
        name:SetWidth(width-210)
    end
    panel:SetScript("OnSizeChanged",Layout)
    Layout()
end
local function BuildEditor(host)
    local hint=Label(host,"原版调色可保留按钮贴图的渐变和各状态。",8,-8)
    hint:SetWidth(398);hint:SetJustifyH("LEFT")
    local editor={swatches={},parent=host}
    module.editors[#module.editors+1]=editor
    Label(host,"样式",8,-51)
    editor.modeDropdown=CreateFrame("DropdownButton",nil,host,"WowStyle1DropdownTemplate")
    module.Exclude(editor.modeDropdown)
    editor.modeDropdown:SetSize(278,26)
    editor.modeDropdown:SetPoint("TOPLEFT",82,-42)
    editor.modeDropdown:SetupMenu(function(_,root)
        local function AddStyle(key,label)
            root:CreateRadio(label,function()
                return module.GetConfig().mode==key
            end,function()
                ClosePalette(editor)
                module.CloseColorPicker()
                if popup then popup:Hide() end
                local value=module.GetConfig()
                value.mode=key
                module.Save(value)
            end)
        end
        for _,mode in ipairs(modes) do AddStyle(mode.key,mode.label) end
        local names=module.GetPaletteNames()
        if #names>0 then root:CreateTitle("已保存配色") end
        if #names>8 then root:SetScrollMode(320) end
        for _,name in ipairs(names) do AddStyle("palette:"..name,name) end
    end)
    local parent=CreateFrame("Frame",nil,host)
    parent:SetAllPoints(host)
    editor.options=parent
    editor.paletteToggle=Button(host,"原版调色",96,26)
    editor.paletteToggle:SetPoint("TOPRIGHT",-18,-42)
    editor.paletteToggle:SetScript("OnClick",function()
        if editor.paletteFrame and editor.paletteFrame:IsShown() then ClosePalette(editor);return end
        module.CloseColorPicker()
        if popup then popup:Hide() end
        local draft,name=module.GetPaletteDraft()
        editor.paletteDraft=draft
        if not editor.paletteFrame then BuildPaletteEditor(editor) end
        editor.options:Hide()
        editor.paletteFrame:Show()
        editor.paletteStatus:SetText("")
        editor.baseDropdown:GenerateMenu()
        editor.paletteSlider:SetValue(draft.saturation*100)
        editor.paletteName:SetText(name or "")
        editor.paletteToggle:SetText("返回设置")
        editor.RefreshPalette()
    end)
    Label(parent,"材质",8,-94)
    editor.material=Button(parent,"",278,26)
    editor.material:SetPoint("TOPLEFT",82,-86)
    editor.sample=parent:CreateTexture(nil,"ARTWORK")
    editor.sample:SetPoint("TOPLEFT",82,-118)
    editor.sample:SetSize(278,18)
    editor.material:SetScript("OnClick",function()
        if not popup then popup=BuildPopup() end
        if popup:IsShown() and popup.editor==editor then popup:Hide();return end
        popup.editor=editor
        popup:ClearAllPoints()
        popup:SetPoint("TOPLEFT",editor.material,"BOTTOMLEFT",0,-4)
        popup.offset=0
        popup.search:SetText("")
        popup:Refresh()
        popup:Show()
    end)
    Label(parent,"颜色与透明度",8,-162)
    for index,state in ipairs(module.states) do
        local rowY=-190-(index-1)*38
        Label(parent,state.label,8,rowY-6)
        editor.swatches[state.key]=Swatch(parent,editor,state.key,rowY)
    end
    Label(parent,"边框",8,-356)
    editor.borderGroup=CreateRadioButtonGroup()
    editor.borderOptions={}
    for index,style in ipairs(module.borderStyles) do
        local key=style.key
        local tab=CreateFrame("Button",nil,parent,"MinimalTabTemplate")
        module.Exclude(tab)
        tab:SetSize(90,30)
        tab:SetPoint("TOPLEFT",82+(index-1)*96,-346)
        tab.Text:SetText(style.label)
        editor.borderGroup:AddButton(tab)
        tab:SetScript("OnClick",function()
            module.CloseColorPicker()
            local value=module.GetConfig()
            value.border.style=key
            module.Save(value)
        end)
        editor.borderOptions[style.key]=tab
    end
    Label(parent,"边框颜色",8,-396)
    editor.borderColor=Swatch(parent,editor,"border",-390)
    Label(parent,"预览",8,-446)
    editor.preview=Button(parent,"按钮预览",210,28)
    module.Exclude(editor.preview)
    editor.preview:SetPoint("TOPLEFT",8,-470)
    editor.disabled=Button(parent,"禁用预览",140,28)
    module.Exclude(editor.disabled)
    editor.disabled:SetPoint("LEFT",editor.preview,"RIGHT",12,0)
    editor.disabled:Disable()
    editor.closePreview=CreateFrame("Button",nil,parent,"UIPanelCloseButton")
    module.Exclude(editor.closePreview)
    editor.closePreview:SetSize(28,28)
    editor.closePreview:SetPoint("LEFT",editor.disabled,"RIGHT",8,0)
    editor.closePreview:SetScript("OnClick",nil)
    local reset=Button(parent,"恢复默认",112,26)
    reset:SetPoint("TOPLEFT",8,-520)
    reset:SetScript("OnClick",function() module.Reset() end)
    editor.status=Label(parent,"",8,-560)
    editor.status:SetWidth(398);editor.status:SetJustifyH("LEFT")
    editor.status:SetHeight(32)
    host:SetScript("OnShow",module.RefreshSettings)
    host:SetScript("OnHide",function()
        editor.modeDropdown:CloseMenu()
        ClosePalette(editor)
        if popup and popup.editor==editor then popup:Hide() end
        if pickerSession and pickerSession.editor==editor then module.CloseColorPicker() end
    end)
    local function Layout()
        local width=math.max(420,host:GetWidth())
        hint:SetWidth(width-16)
        editor.status:SetWidth(width-16)
        editor.modeDropdown:SetWidth(width-208)
        editor.material:SetWidth(width-100)
        editor.sample:SetWidth(width-100)
        for _,swatch in pairs(editor.swatches) do swatch:SetWidth(width-100) end
        editor.borderColor:SetWidth(width-100)
        local tabWidth=math.floor((width-100)/3)
        for index,style in ipairs(module.borderStyles) do
            local tab=editor.borderOptions[style.key]
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT",82+(index-1)*tabWidth,-346)
            tab:SetWidth(tabWidth-6)
        end
        editor.preview:SetWidth(math.floor((width-56)*0.6))
        editor.disabled:SetWidth(math.floor((width-56)*0.4)-12)
    end
    host:SetScript("OnSizeChanged",Layout)
    Layout()
    host:SetHeight(module.settingsHeight)
    module.RefreshSettings()
end
function module.BuildSettings(parent)
    if module.panel then return module.panel end
    local panel=CreateFrame("Frame",nil,parent)
    panel:SetAllPoints(parent)
    module.panel=panel
    local scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",8,-8)
    scroll:SetPoint("BOTTOMRIGHT",-28,8)
    local content=CreateFrame("Frame",nil,scroll)
    content:SetSize(420,module.settingsHeight)
    scroll:SetScrollChild(content)
    local function Layout()
        content:SetWidth(math.max(420,panel:GetWidth()-36))
    end
    panel:SetScript("OnSizeChanged",Layout)
    Layout()
    BuildEditor(content)
    return panel
end
