local Dora = require('Dora')
local sounds = {}
local function play(name)
  if sounds[name] == nil then
    sounds[name] = Dora.AudioSource('Audio/'..name..'.wav', false) or false
    if sounds[name] then sounds[name].volume = name=='tap' and .14 or .28 end
  end
  local source = sounds[name]
  if source then
    if source.playing then source:stop() end
    source:playBackground()
  end
end

return require('Front')(play)
