local Rules = {}
local Run = {}
Run.__index = Run

Rules.pieces = {
  cm = 'cm', cm2 = 'cm²', answer = '答：24 厘米',
  title = 'My School', otherTitle = 'My Family', paragraph = '首行缩进',
}

local function notebook(subject, page, earliest, latest, slots)
  return {
    subject = subject, page = page, earliest = earliest, latest = latest,
    slots = slots, pasted = {}, status = 'fresh',
  }
end

local function mathBook(page, earliest, latest)
  return notebook('math', page, earliest, latest, {
    {label = '单位', answer = 'cm'}, {label = '答句', answer = 'answer'},
  })
end

function Rules.new()
  return setmetatable({
    time = 0, remaining = 60, phase = 'practice',
    books = {mathBook('02', 4, 8)}, submitted = {},
  }, Run)
end

function Run:step(dt)
  self.time = self.time + dt
  if self.phase == 'rush' then self.remaining = math.max(0, self.remaining - dt) end
  if self.phase == 'rush' and self.remaining == 0 then
    self.phase = 'overtime'
    return 'bell'
  end
end

function Run:beginRush()
  if self.phase ~= 'practice' or not self.books[1].grade then return false end
  self.phase = 'rush'
  self.books = {
    mathBook('03', 8, 11), notebook('english', '08', 5, 8, {
      {label = '标题', answer = 'title'}, {label = '格式', answer = 'paragraph'},
    }),
  }
  return true
end

function Run:writingState(index)
  local book = self.books[index]
  if not book or book.status ~= 'writing' then return book and book.status end
  local elapsed = self.time - book.started
  if elapsed < book.earliest then return 'writing', elapsed end
  if elapsed <= book.latest then return 'ready', elapsed end
  return 'overrun', elapsed
end

function Run:pen(index)
  local book = self.books[index]
  if not book then return false end
  if book.status == 'fresh' then
    book.started, book.status = self.time, 'writing'
    return 'start'
  end
  if book.status ~= 'writing' then return false end
  local timing, elapsed = self:writingState(index)
  if timing == 'ready' then book.quality = 40
  elseif timing == 'overrun' then book.quality = math.max(12, 27 - math.floor((elapsed - book.latest) * 4))
  else book.quality = math.floor(32 * elapsed / book.earliest) end
  book.status, book.timing, book.stopped = 'stopped', timing, elapsed
  return timing
end

function Run:erase(index)
  local book = self.books[index]
  if not book or book.status ~= 'stopped' then return false end
  book.status, book.quality, book.stopped, book.timing = 'fresh', nil, nil, nil
  return true
end

function Run:paste(index, slot, piece)
  local book = self.books[index]
  if not book or book.grade or not book.slots[slot] then return false end
  if piece and not Rules.pieces[piece] then return false end
  book.pasted[slot] = piece
  return true
end

function Run:submit(index)
  local book = self.books[index]
  if not book or book.status ~= 'stopped' then return false end
  local format = 0
  for i, slot in ipairs(book.slots) do
    if book.pasted[i] == slot.answer then format = format + 20 end
  end
  local timing = self.phase == 'overtime' and 0 or 20
  book.grade = {body = book.quality, format = format, timing = timing, total = book.quality + format + timing}
  book.status = 'submitted'
  if self.phase ~= 'practice' then
    self.submitted[#self.submitted + 1] = book
    if #self.submitted == #self.books then self.phase = 'done' end
  end
  return book.grade
end

return Rules
