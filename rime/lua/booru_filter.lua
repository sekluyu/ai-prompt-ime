local M = {}

local colors = {'red', 'orange', 'yellow', 'green', 'cyan', 'blue', 'purple',
  'pink', 'black', 'white', 'gray', 'brown', 'gold', 'silver', 'cream', 'tan'}
local species = {'fox', 'wolf', 'dog', 'cat', 'tiger', 'lion', 'leopard',
  'cheetah', 'snow leopard', 'rabbit', 'deer', 'bear', 'panda', 'red panda',
  'raccoon', 'otter', 'hyena', 'horse', 'goat', 'sheep', 'dragon', 'wyvern',
  'gryphon', 'unicorn'}
local random_kinds = {['random fur color']='single', ['random single-color fur']='single',
  ['random two-tone fur']='double', ['random species']='species'}

-- Whole-portrait sampling follows PromptSelector's module and compatibility
-- design. These English fragments are maintained here for the offline scheme.
local portraits = {
  ['random male portrait'] = {
    code = 'suijinanxiang', person = 'an adult man', pronoun = 'He', outfit = 'male',
    hair = {'short wavy hair', 'neatly side-parted hair', 'a close-cropped haircut',
      'swept-back medium-length hair'},
  },
  ['random female portrait'] = {
    code = 'suijinvxiang', person = 'an adult woman', pronoun = 'She', outfit = 'female',
    hair = {'a chin-length bob', 'shoulder-length waves', 'a loose low ponytail',
      'long straight hair with a side part'},
  },
}
local portrait_scenes = {
  {
    place = 'a window table in a quiet cafe',
    male = {'a navy cardigan over a pale shirt', 'a charcoal blazer over a knit polo'},
    female = {'a cream cardigan over a cotton blouse', 'a tailored blazer over a silk top'},
    pose = {'is seated, holding a coffee cup in both hands', 'is seated, resting one arm on the table'},
    light = {'soft daylight falls across the table from the side', 'overcast window light softens the shadows'},
    camera = {'a seated half-body composition with a 50mm lens',
      'a seated waist-up composition with an 85mm lens'},
  },
  {
    place = 'a shaded woodland path',
    male = {'a lightweight field jacket with dark chinos', 'a cotton overshirt with hiking trousers'},
    female = {'a light utility jacket with olive trousers', 'a chambray shirt with straight-leg trousers'},
    pose = {'walks along the path and glances back', 'pauses on the path and looks toward the trees'},
    light = {'dappled daylight filters through the leaves', 'diffused daylight fills the shade under the trees'},
    camera = {'a full-body environmental composition with a 35mm lens',
      'a three-quarter portrait with a 50mm lens'},
  },
  {
    place = 'a sunlit summer courtyard',
    male = {'a white linen shirt with lightweight trousers', 'a pale cotton polo with beige chinos'},
    female = {'a sage linen dress with a woven belt', 'a pale cotton blouse with a linen skirt'},
    pose = {'stands beside a stone wall, looking off camera', 'walks across the courtyard at an easy pace'},
    light = {'warm late-afternoon sunlight falls from the side', 'sunlight reflected off pale stone fills the shadows'},
    camera = {'a full-body composition with a 35mm lens', 'a three-quarter portrait with a 50mm lens'},
  },
  {
    place = 'a studio with a plain matte backdrop',
    male = {'a dark turtleneck under a tailored jacket', 'a crisp white shirt under a charcoal vest'},
    female = {'a dark blouse under a fitted blazer', 'a high-neck knit top with a tailored waistcoat'},
    pose = {'stands with shoulders turned slightly away', 'stands with relaxed shoulders and faces the camera'},
    light = {'a large softbox lights the face from the side', 'a broad diffused key light gives gentle facial shadows'},
    camera = {'a head-and-shoulders portrait with an 85mm lens',
      'a chest-up composition with a 105mm lens'},
  },
  {
    place = 'a city sidewalk on a cool evening',
    male = {'a wool overcoat over a crew-neck sweater', 'a padded jacket over a dark knit top'},
    female = {'a belted wool coat over a ribbed sweater', 'a quilted jacket over a high-neck knit top'},
    pose = {'walks past the shop windows and looks to one side', 'pauses near a shop entrance and turns toward the light'},
    light = {'warm shop lights mix with blue twilight', 'a shop window casts a warm side light against the cool evening'},
    camera = {'a full-body street portrait with a 35mm lens', 'a three-quarter street portrait with a 50mm lens'},
  },
}

local function pick(options)
  return options[math.random(#options)]
end

local portrait_expressions = {'a calm expression', 'a slight smile', 'a thoughtful expression'}

local function random_portrait(profile)
  local scene = pick(portrait_scenes)
  local expression = pick(portrait_expressions)
  return 'An editorial photograph of ' .. profile.person .. ' with ' .. pick(profile.hair)
    .. ' and ' .. expression .. ', wearing ' .. pick(scene[profile.outfit]) .. '. '
    .. 'The setting is ' .. scene.place .. '. '
    .. profile.pronoun .. ' ' .. pick(scene.pose) .. '; ' .. pick(scene.light)
    .. '. Compose the shot as ' .. pick(scene.camera) .. '.'
end

local function random_text(tag, env)
  local kind = random_kinds[tag]
  local profile = portraits[tag]
  if not kind and not profile then return tag end
  kind = kind or tag
  local context = env.engine.context
  local query = context.input or ''
  if env.random_query ~= query then
    env.random_query, env.random_values = query, {}
  end
  if not env.random_values[kind] then
    local text
    if profile then
      text = random_portrait(profile)
    elseif kind == 'species' then
      text = species[math.random(#species)]
    else
      local first = math.random(#colors)
      if kind == 'single' then
        text = colors[first] .. ' fur'
      else
        local second = math.random(#colors - 1)
        if second >= first then second = second + 1 end
        text = colors[first] .. ' and ' .. colors[second] .. ' fur'
      end
    end
    env.random_values[kind] = text
  end
  return env.random_values[kind]
end

local function english(tag)
  return (tag:gsub('^__prompt__:', ''))
end

local function plain(label)
  return (label:gsub('〔.-〕', ''))
end

-- Keep the full index in one string. Large Lua tables caused per-key stalls
-- in the supported librime build, even with a pass-through filter.
function M.init(env)
  local file = assert(io.open(rime_api.get_user_data_dir() .. '/booru.annotations.tsv', 'rb'))
  env.annotations = file:read('*a')
  file:close()
  math.randomseed(os.time())
  env.random_values = {}
  local context = env.engine.context
  local function clear() env.random_query, env.random_values = nil, {} end
  env.random_commit = context.commit_notifier:connect(clear)
  env.random_update = context.update_notifier:connect(function(ctx)
    if ctx.input == '' then clear() end
  end)
  assert(env.annotations:sub(1, #'# booru-annotations-v1\t') == '# booru-annotations-v1\t', 'Invalid annotation index; rebuild the scheme')
end

function M.fini(env)
  env.random_commit:disconnect()
  env.random_update:disconnect()
end

local function lookup(blob, target)
  local low, high = 1, #blob
  while low <= high do
    local first = math.floor((low + high) / 2)
    while first > 1 and blob:byte(first - 1) ~= 10 do first = first - 1 end
    local last = blob:find('\n', first, true) or (#blob + 1)
    local tab = blob:find('\t', first, true)
    if not tab or tab >= last then return nil end
    local key = blob:sub(first, tab - 1)
    if key == target then
      return blob:sub(tab + 1, last - 3), blob:sub(last - 1, last - 1) == '1'
    elseif key < target then
      low = last + 1
    else
      high = first - 1
    end
  end
end

function M.comment(cand, env)
  local fallback = lookup(env.annotations, 'L:' .. english(cand.text))
  local context = env.engine.context
  local raw = context.input or cand.preedit or ''
  local query = raw:sub(cand.start + 1, cand._end):gsub("'+$", '')
  local prefix = 'M:' .. #cand.text .. ':' .. cand.text .. ':'
  local matched, primary = lookup(env.annotations, prefix .. query)
  local completion = false
  if not matched and cand.comment then
    -- Native table completion comments expose the remaining code. Direct lookup
    -- avoids walking all aliases or materializing the lazy candidate stream.
    local rest = cand.comment:match('^~([a-z]+)$')
    if rest then
      matched, primary = lookup(env.annotations, prefix .. query .. rest)
      completion = true
    end
  end
  if not matched then return fallback end
  if matched:find('〔作品〕', 1, true) or matched:find('〔作品角色〕', 1, true) then
    return matched, completion
  end
  if fallback and not primary and plain(matched) ~= plain(fallback) then
    return plain(matched) .. ' · ' .. plain(fallback) .. (matched:match('(〔.*)$') or '')
  end
  return matched
end

function M.func(input, env)
  -- Ranking lives in the native dictionary. Keep its lazy, exact-before-prefix
  -- order and remove repeated final text across the whole candidate stream.
  local seen = {}
  for cand in input:iter() do
    local label, hidden = M.comment(cand, env)
    local tag = english(cand.text)
    local portrait = portraits[tag]
    -- Work lists and whole prompts are available on exact input only.
    hidden = hidden or (portrait and env.engine.context.input ~= portrait.code)
    if label and not hidden then
      local text = random_text(tag, env):gsub('([\\()])', '\\%1')
      if label:find('〔待续写〕', 1, true) then
        text = text .. ' '
      elseif not portrait and env.engine.context:get_option('booru_separator') then
        text = text .. ','
        if env.engine.context:get_option('booru_space') then text = text .. ' ' end
      end
      if not seen[text] then
        seen[text] = true
        local out = Candidate(cand.type, cand.start, cand._end, text, label)
        out.quality, out.preedit = cand.quality, cand.preedit
        yield(out)
      end
    elseif not hidden and not seen[cand.text] then
      seen[cand.text] = true
      yield(cand)
    end
  end
end
return M
