-- Item ID index. Names and tooltips are requested from the game only on demand.
local _,ns=...
local D=ns.Distribution
local function sources()
    return {
        {title="Barrow Deeps",
            {name="Chillhowl",ids={18204,277172,278555,278607,278611,278615,278616,278656,278657,278666,279493}},
            {name="Khalith the Dreadspinner",ids={277174,278659,278660,278664,278934,278935,278936,278938,278939,278942,279496}},
            {name="Amethrax",ids={277179,278614,278658,278662,278663,278914,278918,278919,278920,278921,279494}},
            {name="Elder Tangleclaw",ids={277175,278668,278669,278947,278958,278959,278960,278961,278962,278963,279497}},
            {name="Well of Sorrow",ids={277178,278661,278667,278927,278928,278929,278930,278931,278932,278933,279495}},
            {name="Ravus and Darlissa",ids={278556,278670,278916,278964,278965,278966,278967,278968,278969,279034,279035,279036,279498}},
            {name="Del'lynar Songwood",ids={278665,278671,278937,278940,278941,278943,278945,278971,278975,279499}},
            {name="Sonya Darkhallow *",ids={269027,278944,278976,278977,278978,278979,278980,278981,279037,279038,279039,279503}},
            {name="Umbrinoth *",ids={278613,278655,278678,278913,278924,278925,278946,278951,278956,278970,278985,278988}},
            {name="Trash",ids={275985,278991,278992,279511,279512}},
        },
        {title="Hyjal Summit",
            {name="Bandalar",ids={18202,278202,278203,278204,278205,278206,278207,278208,278209,278210,278211,278212,278213,278214,278215,278496,278509,278513,278519}},
            {name="Time-Lost Battalion",ids={278218,278254,278255,278256,278257,278258,278259,278260,278263,278264,278266,278267,278268,278269,278498,278520,278526,278539,279489}},
            {name="Old Gloomlurker",ids={278226,278227,278413,278414,278416,278417,278418,278419,278420,278421,278422,278424,278425,278426,278503,278508,278510,278514}},
            {name="Kathris the Haunted",ids={278229,278445,278449,278450,278453,278463,278474,278505,279028,279029,279030}},
            {name="Elder Minderel",ids={278222,278223,278312,278313,278314,278315,278316,278317,278318,278319,278320,278321,278322,278323,278480,278501,278541,278542,278544}},
            {name="Council of Thorns *",ids={278392,278407,278409,278411,278443,278446,278447,278454,278455,278456,278457,278458,278459,278460,278506,278522,279488,279490}},
            {name="Ancient of Decay",ids={272403,278216,278217,278236,278237,278238,278239,278240,278247,278248,278250,278251,278253,278270,278271,278497,278511,279484,279485,279486}},
            {name="Sylvestris Dusksong",ids={18203,278219,278220,278272,278273,278274,278275,278277,278278,278280,278294,278295,278296,278297,278298,278499,278537,278546,278547}},
            {name="Gharalis the Abyssal",ids={278228,278428,278430,278431,278432,278433,278434,278435,278436,278438,278439,278440,278442,278504,278545,279491,279492,280206}},
            {name="Anara Chillwind",ids={278221,278299,278300,278301,278302,278303,278304,278305,278306,278307,278308,278309,278310,278311,278500,278524,278538,278540,279487}},
            {name="Tracker Stillwind",ids={16665,278224,278389,278390,278393,278410,278412,278451,278502,279040,279041,279042}},
            {name="Nythus the Dreambound *",ids={266151,278394,278395,278405,278408,278429,278441,278444,278448,278461,278464,278473,278475,278476,278507}},
            {name="The Wild King *",ids={278427,278477,278478,278481,278486,278487,278488,278495,279024,279025,279026,279482,280205,280207,280208,280209,280210,280211,280212,280213,291869}},
            {name="Trash",ids={279513,279514,279515,279516,279517,279518,279519}},
        },
        {title="Onyxia's Lair",
            {name="Onyxia",ids={15410,17064,17067,17068,17075,17078,17966,18205,18423,18705,18813,228162,228165,228166,278548,278549,278550,278551,278552,278553,279031,279032,279033,279047}},
        },
    }
end
-- Build one lookup from the same drop lists used by the picker.
local indexed,byItem
local function index()
    if indexed then return indexed end
    indexed,byItem=sources(),{}
    local order=0
    for _,raid in ipairs(indexed) do
        for _,boss in ipairs(raid) do
            order=order+1
            local source={order=order,name=boss.name,raid=raid.title}
            for _,id in ipairs(boss.ids) do byItem[id]=source end
        end
    end
    return indexed
end
function D.sourceFor(id)
    index()
    return byItem[id] or {order=999,name=ns.L["Not in the catalog"],raid=""}
end

local pending,repaint,queued={}
local function loaded(id,ok)
    if not pending[id] or ok==false or queued or not D.browser or not D.browser:IsShown() then return end
    queued=true
    C_Timer.After(0.15,function()
        queued=false
        if D.browser:IsShown() and repaint then repaint() end
    end)
end
ns.onIfExists("GET_ITEM_INFO_RECEIVED",loaded)
ns.onIfExists("ITEM_DATA_LOAD_RESULT",loaded)
local S=ns.Skin
local rowH,viewH=53,424
local function itemScroll(f)
    if f.itemScroll then return f.itemScroll end
    local scroll=CreateFrame("ScrollFrame",nil,f)
    scroll:SetPoint("TOPLEFT",f,"TOPLEFT",246,-102-f.bannerSpace)
    scroll:SetSize(550,viewH)
    local content=CreateFrame("Frame",nil,scroll)
    content.pool,content.bannerSpace={},0
    content:SetSize(550,viewH)
    scroll:SetScrollChild(content)
    scroll.child=content
    local bar=S.scrollBar(f,scroll)
    bar:SetPoint("TOPLEFT",scroll,"TOPRIGHT",6,0)
    bar:SetHeight(viewH)
    local function wheel(_,delta)
        S.scrollTo(scroll,S.scrollOffset(scroll)-delta*rowH)
    end
    for _,part in ipairs({scroll,bar,bar.thumb}) do
        part:EnableMouseWheel(true)
        part:SetScript("OnMouseWheel",wheel)
    end
    f:HookScript("OnHide",function()
        if bar.thumb.grab then bar.thumb:GetScript("OnMouseUp")(bar.thumb) end
    end)
    f.itemScroll=scroll
    return scroll
end
function D.catalog(pane)
    local w=D.widgets
    local f=D.browser or D.window(830,614)
    D.browser=f
    local raids=index()
    local r,b=1,1
    local scroll=itemScroll(f)
    local content=scroll.child
    local title=(pane.raidTitle or ""):lower()
    if title:find("onyxia",1,true) then r=3 elseif title:find("hyjal",1,true) then r=2 end
    local function paint(resetPosition)
        local offset=resetPosition==true and 0 or S.scrollOffset(scroll)
        w.reset(content)
        pending={}
        w.reset(f)
        w.strip(f,8,8,814,45,.045,.107,.077)
        w.label(f,20,19,700,ns.L["RESERVATION CATALOG"],17)
        w.button(f,770,16,38,"X",function() f:Hide() end,true,"danger")
        for i,a in ipairs(raids) do
            w.button(f,18+(i-1)*266,62,260,a.title,function()r=i;b=1;paint(true)end,true,r==i and "primary" or nil)
        end
        for i,v in ipairs(raids[r]) do
            w.button(f,18,100+(i-1)*31,218,v.name,function()b=i;paint(true)end,true,b==i and "primary" or nil)
        end
        local ids=raids[r][b].ids
        content:SetHeight(math.max(viewH,#ids*rowH))
        for i=1,#ids do
            local y=(i-1)*rowH
            local it=D.item(ids[i])
            if not it.link then pending[it.id]=true end
            w.strip(content,0,y,550,50)
            w.icon(content,6,y+5,40,it)
            w.label(content,57,y+3,329,it.name)
            w.label(content,57,y+24,329,"#"..it.id.."   "..it.info)
            for j=1,2 do
                w.button(content,392+(j-1)*79,y+10,73,"SR "..j,function()
                    pane.items[j]:SetText(tostring(it.id))
                    f:Hide()
                end,not it.legendary)
            end
        end
        w.label(f,19,551,479,ns.L["* Some drops unconfirmed. SR 1 / SR 2 fills in the ID."])
        w.label(f,19,576,740,ns.L["Confirm with \"Save reservations\" on the chosen event."])
        w.label(f,510,551,191,ns.L["Items: %d"]:format(#ids))
        w.button(f,716,541,95,ns.L["Refresh"],function() paint(false) end)
        f:Show()
        S.scrollTo(scroll,offset)
    end
    repaint=paint
    paint(true)
end
