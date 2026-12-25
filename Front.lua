local Dora = require('Dora')
local Rules = require('Rules')
local Vec, Color, Rect = Dora.Vec2, Dora.Color, Dora.Rect
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local function clamp(value, lower, upper) return min(upper, max(lower, value)) end

local W = 400
local ink, softInk, cream, white = 0x253C39, 0x4D635B, 0xFFF6DE, 0xFFFCED
local pale, wood, shadow = 0xEDE3BF, 0xDDB17E, 0x694431
local green, lightGreen, red, lightRed = 0x386C57, 0xCDE6BC, 0xA84134, 0xFFD6C2
local blue, lightBlue, gold = 0x305C80, 0xDBEAF0, 0xF4CC76
local names = {math = '数学', english = '英语'}
local tabs = {'便签', '赶稿', '补格式', '交作业'}
local stateText = {fresh='待赶稿',writing='正在写',ready='现在收笔',overrun='写串行了',stopped='已收笔',submitted='已交'}
local hints = {math='cm · 答：24 厘米', english='My School · 首行缩进'}
local pool = {math={'cm','cm2','answer'},english={'title','otherTitle','paragraph'}}

return function(sound, manual)
  local stage = Dora.Node():addTo(Dora.Director.ui)
  local stencil = Dora.DrawNode()
  local clip = Dora.ClipNode(stencil):addTo(stage)
  local background = Dora.DrawNode():addTo(clip)
  local drawing = Dora.DrawNode():addTo(clip, 1)
  local words = Dora.Node():addTo(clip, 2)
  local penTop = Dora.DrawNode():addTo(clip, 3)
  local floatWords = Dora.Node():addTo(clip, 4)
  local input = Dora.Node():addTo(stage, 5)
  local H, vw, vh, top, bottom = 740, 0, 0, 0, 0
  local labels, hits, hitOrder = {}, {}, {}
  local clock, run, screen, station, active = 0, nil, 'home', 1, 1
  local held, selectedPiece, paused, grade, toast, toastUntil
  local previous = {}

  local function tint(rgb, alpha)
    return Color((floor((alpha or 1) * 255 + .5) << 24) | rgb)
  end
  local function point(x, y) return Vec(x-W/2, H/2-y) end
  local function box(x,y,w,h,color,alpha,layer)
    if w > 0 and h > 0 then
      (layer or drawing):drawRect(Rect(x-W/2,H/2-y-h,w,h),tint(color,alpha))
    end
  end
  local function line(x1,y1,x2,y2,r,color,alpha,layer)
    (layer or drawing):drawSegment(point(x1,y1),point(x2,y2),r,tint(color,alpha))
  end
  local function shape(points,color,alpha,layer)
    local vertices = {}
    for i=1,#points,2 do vertices[#vertices+1]=point(points[i],points[i+1]) end
    (layer or drawing):drawPolygon(vertices,tint(color,alpha))
  end
  local function oval(x,y,rx,ry,color,alpha,layer)
    local points = {}
    for i=0,15 do
      local a=i*math.pi/8
      points[#points+1]=x+math.cos(a)*rx
      points[#points+1]=y+math.sin(a)*ry
    end
    shape(points,color,alpha,layer)
  end
  local function round(x,y,w,h,r,color,alpha,layer)
    r=min(r,w/2,h/2)
    box(x+r,y,w-2*r,h,color,alpha,layer)
    box(x,y+r,r,h-2*r,color,alpha,layer)
    box(x+w-r,y+r,r,h-2*r,color,alpha,layer)
    if r>0 then
      for _,xx in ipairs({x+r,x+w-r}) do
        for _,yy in ipairs({y+r,y+h-r}) do oval(xx,yy,r,r,color,alpha,layer) end
      end
    end
  end
  local function label(key, value, x, y, size, color, align, layer)
    local item = labels[key]
    if not item then
      item = assert(Dora.Label('sarasa-mono-sc-regular',size)):addTo(layer or words)
      item.anchor = Vec(align or .5,.5)
      labels[key] = item
    end
    item.visible, item.position, item.color3 = true, point(x,y), Dora.Color3(color)
    if item.text ~= value then item.text = value end
  end
  local function hit(id,x,y,w,h)
    hits[id]={x=x,y=y,w=w,h=h}
    hitOrder[#hitOrder+1]=id
  end
  local function button(id, value, x,y,w,h,bg,fg,size)
    round(x,y+3,w,h,8,shadow,.22)
    round(x,y,w,h,8,bg)
    label('btn'..id,value,x+w/2,y+h/2,size or 17,fg)
    hit(id,x,y,w,h)
  end
  local function inside(bounds,x,y)
    return bounds and x>=bounds.x and x<=bounds.x+bounds.w and y>=bounds.y and y<=bounds.y+bounds.h
  end
  local function target(x,y)
    for i=#hitOrder,1,-1 do
      local id = hitOrder[i]
      if inside(hits[id],x,y) then return id end
    end
  end
  local function paper(x,y,w,h,edge)
    round(x+2,y+6,w,h,10,shadow,.25)
    round(x,y,w,h,10,edge or pale)
    round(x+1,y+1,w-3,h-6,9,white)
    for yy=y+34,y+h-12,18 do box(x+13,yy,w-26,1,0xBDD5D4,.63) end
    box(x+31,y+10,1,h-23,0xDF8E83,.53)
  end
  local function pencil(x,y,scale,layer)
    shape({x,y,x+8*scale,y-22*scale,x+66*scale,y-62*scale,x+79*scale,y-44*scale,x+21*scale,y-5*scale},ink,1,layer)
    shape({x+9*scale,y-21*scale,x+65*scale,y-60*scale,x+76*scale,y-45*scale,x+20*scale,y-7*scale},0xF2B445,1,layer)
    shape({x+9*scale,y-21*scale,x+68*scale,y-58*scale,x+72*scale,y-53*scale,x+15*scale,y-14*scale},0xFFE997,1,layer)
    shape({x+65*scale,y-60*scale,x+74*scale,y-66*scale,x+85*scale,y-50*scale,x+76*scale,y-45*scale},0xDC836F,1,layer)
    shape({x+3*scale,y-2*scale,x+10*scale,y-21*scale,x+20*scale,y-7*scale},cream,1,layer)
    shape({x,y,x+5*scale,y-12*scale,x+11*scale,y-4*scale},ink,1,layer)
  end
  local function bell(x,y,s,color)
    oval(x,y-5*s,8*s,9*s,color)
    box(x-8*s,y-6*s,16*s,11*s,color)
    line(x-10*s,y+5*s,x+10*s,y+5*s,1.5*s,color)
    oval(x,y+9*s,2.8*s,2*s,color)
    line(x-15*s,y-5*s,x-18*s,y-9*s,1*s,color)
    line(x+15*s,y-5*s,x+18*s,y-9*s,1*s,color)
  end
  local function drawDesk()
    background:clear()
    box(0,0,W,H,wood,1,background)
    for i=0,8 do
      local y=90+i*112
      box(0,y,W,2,0xA56745,.28,background)
      box(0,y+3,W,1,0xFFE2AA,.51,background)
      for j=1,4 do
        local x=(57*i+103*j)%W
        line(x,y+19+j*16,x+31+(j*11)%30,y+19+j*16,.6,0xA56745,.26,background)
      end
    end
    shape({0,0,116,0,400,305,400,449},0xFFEDD0,.14,background)
    box(0,0,W,top+91,0x31594D,1,background)
    box(0,top+87,W,4,0x203D36,1,background)
    for x=8,400,24 do
      line(x,top+73,x+12,top+73,.5,0xADC7A1,.25,background)
    end
  end
  local function layout()
    local size = Dora.View.size
    vw,vh = size.width,size.height
    H = clamp(W*vh/max(1,vw),676,886)
    local scale = min(vw/W,vh/H)
    stage.scaleX,stage.scaleY = scale,scale
    input.size = Dora.Size(W,H)
    top,bottom=0,0
    local safe, visual = Dora.App.safeArea,Dora.App.visualSize
    if safe and visual and safe.height>0 and visual.height>0 and scale>0 and Dora.App.platform~='macOS' then
      local pad=max(0,(vh-H*scale)/2)
      top=clamp(((visual.height-safe.top)*vh/visual.height-pad)/scale,0,35)
      bottom=clamp((safe.bottom*vh/visual.height-pad)/scale,0,31)
    end
    stencil:clear()
    box(0,0,W,H,white,1,stencil)
    drawDesk()
  end
  local function stateColor(state)
    if state=='ready' or state=='submitted' then return green,lightGreen end
    if state=='overrun' then return red,lightRed end
    if state=='writing' then return blue,lightBlue end
    return softInk,pale
  end
  local function meter(x,y,w,h,book,elapsed)
    local total=book.latest+2
    local from,to=w*book.earliest/total,w*book.latest/total
    round(x,y,w,h,h/2,pale)
    box(x+from,y,to-from,h,lightGreen)
    box(x+to,y,w-to-5,h,lightRed)
    if elapsed then
      local X=x+clamp(clamp(elapsed/total,0,1)*w,2,w-2)
      line(X,y-3,X,y+h+3,2.2,ink)
    end
  end
  local function openBook(x,y,w,h,book)
    local cover = book.subject=='math' and 0x75A980 or 0x6E99B7
    round(x-4,y+2,w+8,h+4,12,cover)
    paper(x,y,w,h,pale)
    for i=0,4 do
      local yy=y+26+i*25
      oval(x+13,yy,3.4,3.4,ink)
      line(x-5,yy-1,x+12,yy-1,1.6,0x6A7265)
      line(x-5,yy-2,x+9,yy-2,.5,white)
    end
  end
  local function home()
    local cy = H*.52
    local titleY = top+159
    bell(34,top+41,.9,gold)
    label('homeDay','早读前',58,top+41,17,cream,0)
    label('homeTitle','小题狂做',200,titleY,54,ink)
    line(104,titleY+38,290,titleY+38,3.5,0xB4543E)
    label('homePitch','两本作业，一分钟。',200,titleY+65,19,ink)
    openBook(62,cy-79,260,181,{subject='math'})
    label('coverSubject','数学作业本',183,cy-46,24,green)
    label('coverEquation','( 8 + 4 ) × 2 = 24',168,cy+1,20,blue)
    line(110,cy+31,240,cy+31,1.5,blue,.4)
    line(110,cy+52,212,cy+52,1.5,blue,.4)
    round(249,cy-81,91,48,4,gold)
    label('coverSticky','快收了！',294,cy-57,17,red)
    pencil(249,cy+77,1.33,drawing)
    button('start','开始补作业',49,H-bottom-123,302,58,green,white,23)
    label('coverRules','赶稿 · 收笔 · 补格式 · 交本子',200,H-bottom-38,15,ink)
  end
  local function header()
    label('gameTitle','小题狂做',20,top+29,26,cream,0)
    label('phaseTitle',run.phase=='practice' and '课前练习' or '早读前 · 补交两本',21,top+59,14,0xDCE6B7,0)
    bell(272,top+37,.8,run.phase=='overtime' and 0xFF9A75 or gold)
    local sec=math.ceil(run.remaining)
    local timer=run.phase=='practice' and '练习' or (run.phase=='overtime' and '迟交' or string.format('%02d:%02d',floor(sec/60),sec%60))
    label('timer',timer,322,top+37,21,sec<=10 and 0xFFAA83 or white)
    button('pause','Ⅱ',353,top+15,40,48,0x274C42,cream,19)
  end
  local function tickets(y)
    for i,book in ipairs(run.books) do
      local x=16+(i-1)*185
      local bg = book.subject=='math' and lightGreen or lightBlue
      round(x,y+3,168,53,7,shadow,.25)
      round(x,y,168,53,7,active==i and bg or cream)
      if active==i then box(x+8,y+50,152,3,book.subject=='math' and green or blue) end
      label('ticket'..i,names[book.subject]..' P.'..book.page,x+12,y+17,16,ink,0)
      local state=run:writingState(i)
      local color=stateColor(state)
      label('ticketStatus'..i,stateText[state],x+12,y+37,13,color,0)
      hit('book'..i,x,y,168,53)
    end
  end
  local function monitoring(y)
    for i=1,2 do
      local x=16+(i-1)*185
      local book=run.books[i]
      local state, elapsed=run:writingState(i)
      local fg,bg=stateColor(state)
      round(x,y,168,57,8,book and bg or pale)
      local prefix=book and names[book.subject] or ('书位 '..i)
      label('monitor'..i,prefix,x+9,y+15,15,ink,0)
      label('monitorStatus'..i,book and stateText[state] or '空',x+158,y+15,13,fg,1)
      if book and elapsed then meter(x+10,y+34,148,8,book,elapsed) end
      if book then hit('desk'..i,x,y,168,57) end
    end
  end
  local function tips(base, value)
    label('hint',value,200,base,13,ink)
  end
  local function drawOrder(y,book)
    paper(29,y+3,342,180,gold)
    round(53,y-4,111,45,5,gold)
    label('orderTag','作业便签',108,y+19,17,ink)
    label('orderTitle',names[book.subject]..' · 第 '..book.page..' 页',69,y+69,24,ink,0)
    label('orderLabel','补格式时照着贴',69,y+106,14,softInk,0)
    label('orderRecipe',hints[book.subject],69,y+140,18,blue,0)
    button('gotoPen','去赶稿',46,y+199,308,50,green,white,20)
  end
  local function drawWriting(y,book)
    local state,elapsed = run:writingState(active)
    local age = elapsed or book.stopped or 0
    local correctRows = floor(clamp(age/book.earliest,0,1)*4+.12)
    local rows = book.subject=='math' and {'8 + 4 = 12','12 × 2 = 24','所以这条线段','全长就是 24。'} or {'This is my school.','We read in the morning.','I like my classroom.','It is bright and warm.'}
    openBook(30,y,340,149,book)
    label('penTitle',names[book.subject]..'　P.'..book.page,73,y+18,18,ink,0)
    for i=1,correctRows do label('draft'..i,rows[i],75,y+30+22*i,15,blue,0) end
    if state=='overrun' or book.timing=='overrun' then
      line(75,y+105,214,y+124,1.5,red,.8,penTop)
      line(129,y+132,226,y+107,1.3,red,.8,penTop)
    end
    if elapsed then
      local penX=96+((age/book.earliest*4)%1)*140
      local penY=y+49+min(3,correctRows)*22
      pencil(penX,penY+math.sin(age*38)*3,.95,penTop)
    else
      pencil(271,y+127,1,penTop)
    end
    meter(32,y+161,336,12,book,(elapsed or book.stopped))
    local desc = state=='fresh' and '游标进绿格就收笔' or (state=='stopped' and (book.timing=='ready' and '正文写齐了！' or (book.timing=='writing' and '收早了，缺尾行' or '收晚了，正文串行')) or stateText[state])
    if state=='submitted' then desc='已交作业' end
    local fg=stateColor(state)
    label('penCaption',desc,200,y+188,16,fg)
    if state=='fresh' then button('pen','开始写',32,y+206,336,48,green,white,20)
    elseif elapsed then button('pen','收笔',32,y+206,336,48,state=='overrun' and red or green,white,20)
    elseif state=='stopped' then
      button('erase','擦了重写',32,y+206,123,48,pale,ink,16)
      button('gotoFormat','去补格式',165,y+206,203,48,green,white,19)
    end
  end
  local function drawFormat(y,book)
    openBook(30,y,340,153,book)
    label('formatRecipe',hints[book.subject],73,y+18,16,blue,0)
    for i,slot in ipairs(book.slots) do
      local sy=y+34+(i-1)*54
      local key=book.pasted[i]
      label('slotLabel'..i,slot.label,72,sy+22,16,ink,0)
      local over=held and held.drag and held.piece and inside({x=137,y=sy,w=193,h=44},held.x,held.y)
      round(137,sy,193,44,6,over and lightGreen or (key and gold or lightBlue))
      label('slot'..i,key and Rules.pieces[key]..'  ×' or '贴到这里',233,sy+22,15,key and ink or softInk)
      if not book.grade then hit('slot'..i,137,sy,193,44) end
    end
    if not book.grade then
      local choices=pool[book.subject]
      for i,key in ipairs(choices) do
        local x=18+(i-1)*123
        button('piece'..i,Rules.pieces[key],x,y+164,118,44,selectedPiece==key and green or cream,selectedPiece==key and white or ink,14)
      end
      if book.status=='stopped' then
        button('gotoHandin','去交作业',32,y+218,336,43,green,white,18)
      else
        tips(y+235,'拖纸条，或点纸条再点格子')
      end
    end
  end
  local function classmate(x,y)
    round(x-49,y+33,98,40,17,blue)
    shape({x-23,y+43,x,y+65,x+23,y+43},white)
    oval(x,y,39,35,ink)
    oval(x,y+9,31,27,0xF2BE93)
    shape({x-32,y-1,x-27,y-19,x+19,y-21,x+34,y+8,x+15,y+2,x+7,y-9,x-5,y+1},ink)
    oval(x-11,y+10,2.4,3,ink)
    oval(x+11,y+10,2.4,3,ink)
    line(x-4,y+21,x+5,y+21,1,red)
    oval(x-20,y+17,4,2,0xDF806C,.65)
    oval(x+20,y+17,4,2,0xDF806C,.65)
  end
  local function drawHandin(y,book)
    classmate(76,y+52)
    round(144,y+25,223,102,11,0x7F573F)
    local hovering=held and held.drag and held.notebook and inside({x=144,y=y+25,w=223,h=102},held.x,held.y)
    round(150,y+30,211,84,7,hovering and green or 0xB78156)
    label('tray','课代表的收作业盘',255,y+72,16,white)
    if book.status=='stopped' then
      hit('tray',144,y+25,223,102)
      button('submit',names[book.subject]..'作业本',32,y+164,336,49,green,white,20)
      tips(y+237,'拖进托盘或点本子提交。少贴会扣分。')
    elseif book.status=='submitted' then
      button('regrade','查看批注',32,y+205,336,49,green,white,20)
    else
      button('gotoPen','先去收笔',32,y+205,336,49,cream,ink,20)
    end
  end
  local function play()
    header()
    local controlsY=H-bottom-64
    local monitorY=controlsY-69
    local ticketY=top+103
    local room = monitorY-ticketY-54
    local y=ticketY+54+max(4,floor((room-286)*.37))
    tickets(ticketY)
    local book=run.books[active]
    if station==1 then drawOrder(y,book)
    elseif station==2 then drawWriting(y,book)
    elseif station==3 then drawFormat(y,book)
    else drawHandin(y,book) end
    monitoring(monitorY)
    if toast and clock<toastUntil then
      round(72,monitorY-30,256,24,7,ink,nil,penTop)
      label('toast',toast,200,monitorY-18,12,white,nil,floatWords)
    end
    for i,name in ipairs(tabs) do
      button('tab'..i,name,14+(i-1)*94,controlsY,90,49,i==station and ink or cream,i==station and white or ink,16)
    end
  end
  local function reviewLine(book)
    if book.timing=='writing' then return '收笔太早，正文少写了几行。' end
    if book.timing=='overrun' then return '收笔太晚，正文写串行了。' end
    for i,slot in ipairs(book.slots) do
      if book.pasted[i]~=slot.answer then return slot.label..'应贴「'..Rules.pieces[slot.answer]..'」。' end
    end
    if book.grade.timing==0 then return '铃响后才交，准时分扣掉了。' end
    return '正文齐了，格式也对！'
  end
  local function overlay()
    local y=H/2-147
    box(0,0,W,H,ink,.63,penTop)
    round(24,y,352,294,12,cream,nil,penTop)
    if paused then
      label('paused','先歇一会儿',200,y+67,29,ink,nil,floatWords)
      local function pauseButton(id,value,by)
        round(55,by,290,52,8,green,nil,penTop)
        label('overlay'..id,value,200,by+26,19,white,nil,floatWords)
        hit(id,55,by,290,52)
      end
      pauseButton('resume','继续补作业',y+111)
      pauseButton('restart','重开',y+180)
      return
    end
    local gradeBook=run.books[grade or active]
    local result=gradeBook and gradeBook.grade
    local heading=screen=='done' and '作业成绩单' or names[gradeBook.subject]..'作业批注'
    label('reportTitle',heading,200,y+35,27,ink,nil,floatWords)
    if screen=='done' then
      local total=0
      for i,book in ipairs(run.books) do
        total=total+book.grade.total
        label('reportSubject'..i,names[book.subject]..' '..book.grade.total..' 分',200,y+116+i*31,18,ink,nil,floatWords)
      end
      label('reportTotal',total..' / 200',200,y+94,39,red,nil,floatWords)
    else
      label('gradeNumber',result.total..' 分',200,y+95,40,red,nil,floatWords)
      label('gradeDetail',string.format('正文 %d    格式 %d    准时 %d',result.body,result.format,result.timing),200,y+150,16,ink,nil,floatWords)
      label('gradeTip',reviewLine(gradeBook),200,y+187,15,red,nil,floatWords)
    end
    local value = screen=='done' and '再补一局' or (run.phase=='practice' and '开始一分钟挑战' or (run.phase=='done' and '看总分' or '继续补作业'))
    round(52,y+225,296,50,7,green,nil,penTop)
    label('gradeNext',value,200,y+250,20,white,nil,floatWords)
    hit('next',52,y+225,296,50)
  end
  local function render()
    drawing:clear()
    penTop:clear()
    for _,item in pairs(labels) do item.visible=false end
    hits,hitOrder={},{}
    if screen=='home' then home() else play() end
    if paused or screen=='review' or screen=='done' then
      hits,hitOrder={},{}
      overlay()
    elseif held and held.piece and held.drag then
      round(clamp(held.x-58,4,280),clamp(held.y-50,0,H-45),116,38,6,gold,nil,penTop)
      label('dragPiece',Rules.pieces[held.piece],clamp(held.x,62,338),clamp(held.y-50,0,H-45)+19,14,ink,nil,floatWords)
    elseif held and held.notebook and held.drag then
      local x,y=clamp(held.x,62,338),clamp(held.y-50,0,H-45)
      round(x-58,y,116,38,6,green,nil,penTop)
      label('dragNotebook',names[run.books[held.notebook].subject]..'作业本',x,y+19,14,white,nil,floatWords)
    end
  end
  local function notice(message)
    toast,toastUntil=message,clock+2.3
  end
  local function start()
    run,screen,active,station=Rules.new(),'play',1,1
    held,selectedPiece,paused,grade,toast=nil,nil,false,nil,nil
    previous={}
  end
  local function toggle(key)
    if key=='start' or key=='restart' then start()
    elseif key=='pause' then paused=true
    elseif key=='resume' then paused=false
    elseif key=='next' then
      if screen=='done' then start()
      elseif run.phase=='practice' then
        if run:beginRush() then screen,station,active,previous='play',1,1,{} end
      elseif run.phase=='done' then screen='done'
      else
        screen,station='play',1
        for i,book in ipairs(run.books) do if not book.grade then active=i; break end end
      end
      selectedPiece=nil
    elseif key:sub(1,3)=='tab' then station,selectedPiece=tonumber(key:sub(4)),nil
    elseif key:sub(1,4)=='book' then active,selectedPiece=tonumber(key:sub(5)),nil
    elseif key:sub(1,4)=='desk' then active,station,selectedPiece=tonumber(key:sub(5)),2,nil
    elseif key=='gotoPen' then station=2
    elseif key=='gotoFormat' then station=3
    elseif key=='gotoHandin' then station=4
    elseif key=='pen' then
      local result=run:pen(active)
      if result then sound(result=='start' and 'start' or (result=='ready' and 'stop' or 'bad')) end
    elseif key=='erase' then
      if run:erase(active) then sound('bad'); notice('已擦掉正文，纸条还在') end
    elseif key:sub(1,4)=='slot' then
      local i=tonumber(key:sub(5))
      if run:paste(active,i,selectedPiece) then sound('paste'); selectedPiece=nil end
    elseif key=='submit' then
      if run:submit(active) then screen,grade='review',active; sound('grade') end
    elseif key=='regrade' then screen,grade='review',active end
  end
  local function down(x,y,id)
    if held then return false end
    local key=target(x,y)
    if not key then return false end
    held={id=id,key=key,x=x,y=y,startX=x,startY=y}
    if key:sub(1,5)=='piece' then
      held.piece=pool[run.books[active].subject][tonumber(key:sub(6))]
      held.book=active
    elseif key=='submit' then
      held.notebook=active
    end
    return true
  end
  local function move(x,y,id)
    if held and held.id==id then
      held.x,held.y=x,y
      if (held.piece or held.notebook) and abs(x-held.startX)+abs(y-held.startY)>9 then held.drag=true end
    end
  end
  local function up(x,y,id)
    if not held or held.id~=id then return end
    move(x,y,id)
    local prior=held
    held=nil
    local key=target(x,y)
    if prior.piece then
      if prior.drag then
        if key and key:sub(1,4)=='slot' and prior.book==active then
          if run:paste(active,tonumber(key:sub(5)),prior.piece) then sound('paste') end
        else notice('纸条弹回了') end
        selectedPiece=nil
      elseif key==prior.key then
        selectedPiece=selectedPiece~=prior.piece and prior.piece or nil
        sound('tap')
      end
    elseif prior.notebook and prior.drag then
      if key=='tray' and prior.notebook==active then toggle('submit')
      else notice('作业本弹回了') end
    elseif key and key==prior.key then
      sound('tap')
      toggle(key)
    end
    render()
  end
  local function step(dt)
    dt=min(max(dt or 0,0),.1)
    clock=clock+dt
    local size=Dora.View.size
    if vw~=size.width or vh~=size.height then held=nil; layout() end
    if not paused and (screen=='play' or (screen=='review' and run.phase~='practice' and run.phase~='done')) then
      if run:step(dt)=='bell' then sound('bell'); notice('铃响了，可以继续补交') end
      for i,book in ipairs(run.books) do
        local state=run:writingState(i)
        if previous[i]~=state then
          if state=='ready' then sound('ready'); notice(names[book.subject]..'进绿区了！') end
          previous[i]=state
        end
      end
    end
    render()
  end
  local function locate(touch)
    local p=stage:convertToNodeSpace(touch.worldLocation)
    return p.x+W/2,H/2-p.y
  end
  input.touchEnabled,input.swallowTouches=true,true
  input:onTapBegan(function(tc)
    if not tc.first or (tc.fromMouse and tc.mouseButton~=1) then tc.enabled=false; return end
    local x,y=locate(tc)
    if not down(x,y,tc.id) then tc.enabled=false end
  end)
  input:onTapMoved(function(tc) local x,y=locate(tc); move(x,y,tc.id) end)
  input:onTapEnded(function(tc) local x,y=locate(tc); up(x,y,tc.id) end)
  stage:onAppEvent(function(event)
    if event=='WillEnterBackground' or event=='WindowHidden' or event=='WindowFocusLost' then
      held,selectedPiece=nil,nil
      if screen=='play' or screen=='review' then paused=true end
    end
  end)
  local oldColor,oldIdled=Dora.Director.clearColor,Dora.App.idled
  Dora.Director.clearColor,Dora.App.idled=Color(0xFF233E36),false
  stage:onCleanup(function()
    Dora.Director.clearColor,Dora.App.idled=oldColor,oldIdled
  end)
  layout()
  render()
  if not manual then stage:schedule(function(dt) step(dt); return false end) end
  return {
    down=down,move=move,up=up,step=step,
    cancel=function() held,selectedPiece=nil,nil; render() end,
    snapshot=function() return {screen=screen,run=run,hits=hits,station=station,active=active,height=H} end,
  }
end
