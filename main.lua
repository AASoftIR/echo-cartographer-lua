-- Echo Cartographer
-- A complete tiny roguelite stealth maze game made with Lua + LÖVE.
-- No images, no music files, no libraries: everything is generated in code.

local TILE = 28
local MAP_W, MAP_H = 33, 21
local WORLD_W, WORLD_H = MAP_W * TILE, MAP_H * TILE
local OFFSET_X, OFFSET_Y = 50, 112

local STATE = "menu"
local game = {}
local map = {}
local pulses = {}
local particles = {}
local enemies = {}
local shards = {}
local stars = {}
local sounds = {}
local fonts = {}
local keys = {}

local TAU = math.pi * 2

local function clamp(v, a, b)
  if v < a then return a end
  if v > b then return b end
  return v
end

local function dist(ax, ay, bx, by)
  local dx, dy = ax - bx, ay - by
  return math.sqrt(dx * dx + dy * dy)
end

local function len(x, y)
  return math.sqrt(x * x + y * y)
end

local function norm(x, y)
  local l = len(x, y)
  if l == 0 then return 0, 0 end
  return x / l, y / l
end

local function rgb(r, g, b, a)
  return r / 255, g / 255, b / 255, a or 1
end

local function cellCenter(cx, cy)
  return OFFSET_X + (cx - 0.5) * TILE, OFFSET_Y + (cy - 0.5) * TILE
end

local function worldToCell(x, y)
  return math.floor((x - OFFSET_X) / TILE) + 1, math.floor((y - OFFSET_Y) / TILE) + 1
end

local function inBounds(cx, cy)
  return cx >= 1 and cy >= 1 and cx <= MAP_W and cy <= MAP_H
end

local function cellAt(cx, cy)
  if not inBounds(cx, cy) then return nil end
  return map[cy][cx]
end

local function isWallCell(cx, cy)
  if not inBounds(cx, cy) then return true end
  return map[cy][cx].wall
end

local function isWallAt(x, y)
  local cx, cy = worldToCell(x, y)
  return isWallCell(cx, cy)
end

local function collideCircle(x, y, r)
  return isWallAt(x - r, y - r) or isWallAt(x + r, y - r)
      or isWallAt(x - r, y + r) or isWallAt(x + r, y + r)
      or isWallAt(x, y - r) or isWallAt(x, y + r)
      or isWallAt(x - r, y) or isWallAt(x + r, y)
end

local function moveCircle(e, dx, dy, r)
  local nx = e.x + dx
  if not collideCircle(nx, e.y, r) then e.x = nx end
  local ny = e.y + dy
  if not collideCircle(e.x, ny, r) then e.y = ny end
end

local function shuffle(t)
  for i = #t, 2, -1 do
    local j = love.math.random(i)
    t[i], t[j] = t[j], t[i]
  end
end

local function freeCellList()
  local list = {}
  for y = 2, MAP_H - 1 do
    for x = 2, MAP_W - 1 do
      if not map[y][x].wall then
        table.insert(list, {x = x, y = y})
      end
    end
  end
  return list
end

local function openNeighborCount(cx, cy)
  local n = 0
  local dirs = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
  for _, d in ipairs(dirs) do
    if not isWallCell(cx + d[1], cy + d[2]) then n = n + 1 end
  end
  return n
end

local function generateMaze(seed)
  love.math.setRandomSeed(seed)
  map = {}
  for y = 1, MAP_H do
    map[y] = {}
    for x = 1, MAP_W do
      map[y][x] = {wall = true, discovered = false, visible = false, echo = 0}
    end
  end

  local function carve(x, y)
    map[y][x].wall = false
    local dirs = {{2, 0}, {-2, 0}, {0, 2}, {0, -2}}
    shuffle(dirs)
    for _, d in ipairs(dirs) do
      local nx, ny = x + d[1], y + d[2]
      if nx > 1 and ny > 1 and nx < MAP_W and ny < MAP_H and map[ny][nx].wall then
        map[y + d[2] / 2][x + d[1] / 2].wall = false
        carve(nx, ny)
      end
    end
  end

  carve(2, 2)

  -- Add a few tiny "broken wall" shortcuts so levels feel organic, not like perfect mazes.
  for _ = 1, 75 do
    local x = love.math.random(3, MAP_W - 2)
    local y = love.math.random(3, MAP_H - 2)
    if map[y][x].wall then
      local horizontal = (not map[y][x - 1].wall) and (not map[y][x + 1].wall)
      local vertical = (not map[y - 1][x].wall) and (not map[y + 1][x].wall)
      if horizontal or vertical then
        map[y][x].wall = false
      end
    end
  end

  -- Handful of small rooms. The maze remains connected because rooms are carved into corridors.
  for _ = 1, 5 do
    local rx = love.math.random(5, MAP_W - 6)
    local ry = love.math.random(5, MAP_H - 6)
    local rw = love.math.random(2, 3)
    local rh = love.math.random(2, 3)
    for yy = ry - rh, ry + rh do
      for xx = rx - rw, rx + rw do
        if inBounds(xx, yy) and xx > 1 and yy > 1 and xx < MAP_W and yy < MAP_H then
          map[yy][xx].wall = false
        end
      end
    end
  end
end

local function revealCircle(x, y, radius, makeVisible)
  local minCx = clamp(math.floor((x - radius - OFFSET_X) / TILE) + 1, 1, MAP_W)
  local maxCx = clamp(math.floor((x + radius - OFFSET_X) / TILE) + 1, 1, MAP_W)
  local minCy = clamp(math.floor((y - radius - OFFSET_Y) / TILE) + 1, 1, MAP_H)
  local maxCy = clamp(math.floor((y + radius - OFFSET_Y) / TILE) + 1, 1, MAP_H)
  for cy = minCy, maxCy do
    for cx = minCx, maxCx do
      local wx, wy = cellCenter(cx, cy)
      if dist(x, y, wx, wy) <= radius then
        map[cy][cx].discovered = true
        if makeVisible then map[cy][cx].visible = true end
        map[cy][cx].echo = 0.65
      end
    end
  end
end

local function revealRing(x, y, radius, thickness)
  local minCx = clamp(math.floor((x - radius - thickness - OFFSET_X) / TILE) + 1, 1, MAP_W)
  local maxCx = clamp(math.floor((x + radius + thickness - OFFSET_X) / TILE) + 1, 1, MAP_W)
  local minCy = clamp(math.floor((y - radius - thickness - OFFSET_Y) / TILE) + 1, 1, MAP_H)
  local maxCy = clamp(math.floor((y + radius + thickness - OFFSET_Y) / TILE) + 1, 1, MAP_H)
  for cy = minCy, maxCy do
    for cx = minCx, maxCx do
      local wx, wy = cellCenter(cx, cy)
      local d = math.abs(dist(x, y, wx, wy) - radius)
      if d < thickness then
        map[cy][cx].discovered = true
        map[cy][cx].visible = true
        map[cy][cx].echo = 1
        if map[cy][cx].wall and love.math.random() < 0.11 then
          table.insert(particles, {
            x = wx + love.math.random(-8, 8), y = wy + love.math.random(-8, 8),
            vx = love.math.random(-25, 25), vy = love.math.random(-25, 25),
            life = 0.42, maxLife = 0.42, size = love.math.random(1, 3), kind = "spark"
          })
        end
      end
    end
  end
end

local function makeTone(freq, duration, volume, wave)
  local rate = 44100
  local samples = math.floor(rate * duration)
  local data = love.sound.newSoundData(samples, rate, 16, 1)
  for i = 0, samples - 1 do
    local t = i / rate
    local fade = 1 - (i / samples)
    local s
    if wave == "noise" then
      s = (love.math.random() * 2 - 1) * fade
    elseif wave == "square" then
      s = ((math.sin(TAU * freq * t) > 0) and 1 or -1) * fade
    else
      s = math.sin(TAU * freq * t) * fade
    end
    data:setSample(i, s * volume)
  end
  return love.audio.newSource(data, "static")
end

local function playSound(name)
  if sounds[name] then
    local s = sounds[name]:clone()
    s:setVolume(game.mute and 0 or 0.75)
    s:play()
  end
end

local function createStars()
  stars = {}
  for i = 1, 90 do
    table.insert(stars, {
      x = love.math.random(0, 1024),
      y = love.math.random(0, 768),
      r = love.math.random(1, 3),
      spd = love.math.random(8, 24) / 10,
      tw = love.math.random() * TAU
    })
  end
end

local function placeThings(level)
  local cells = freeCellList()
  local sx, sy = cellCenter(2, 2)
  game.exit = nil
  shards = {}
  enemies = {}

  table.sort(cells, function(a, b)
    local da = (a.x - 2) * (a.x - 2) + (a.y - 2) * (a.y - 2)
    local db = (b.x - 2) * (b.x - 2) + (b.y - 2) * (b.y - 2)
    return da > db
  end)

  for _, c in ipairs(cells) do
    if not game.exit and c.x > MAP_W * 0.55 and c.y > MAP_H * 0.45 then
      local ex, ey = cellCenter(c.x, c.y)
      if dist(sx, sy, ex, ey) > 520 then game.exit = {cx = c.x, cy = c.y, x = ex, y = ey} end
    end
  end
  if not game.exit then
    local c = cells[1]
    local ex, ey = cellCenter(c.x, c.y)
    game.exit = {cx = c.x, cy = c.y, x = ex, y = ey}
  end

  local candidates = {}
  for _, c in ipairs(cells) do
    local wx, wy = cellCenter(c.x, c.y)
    local far = dist(sx, sy, wx, wy) > 180
    local notExit = dist(wx, wy, game.exit.x, game.exit.y) > 90
    if far and notExit then
      local weight = openNeighborCount(c.x, c.y) <= 1 and 3 or 1
      for _ = 1, weight do table.insert(candidates, c) end
    end
  end
  shuffle(candidates)

  local count = 6 + math.min(level, 3)
  local used = {}
  local function key(c) return c.x .. ":" .. c.y end
  for _, c in ipairs(candidates) do
    if #shards >= count then break end
    if not used[key(c)] then
      used[key(c)] = true
      local wx, wy = cellCenter(c.x, c.y)
      table.insert(shards, {cx = c.x, cy = c.y, x = wx, y = wy, taken = false, pulse = love.math.random() * TAU})
    end
  end

  shuffle(cells)
  local enemyCount = math.min(3 + level, 8)
  for _, c in ipairs(cells) do
    if #enemies >= enemyCount then break end
    local wx, wy = cellCenter(c.x, c.y)
    local farFromStart = dist(sx, sy, wx, wy) > 260
    local farFromExit = dist(game.exit.x, game.exit.y, wx, wy) > 90
    if farFromStart and farFromExit then
      table.insert(enemies, {
        x = wx, y = wy, r = 10, speed = 55 + level * 7,
        targetX = wx, targetY = wy, alert = 0, stun = 0,
        blink = love.math.random() * TAU
      })
    end
  end

  game.totalShards = #shards
end

local function newLevel(level, keepStats)
  game.level = level or 1
  game.seed = os.time() + love.math.random(999999) + game.level * 1777
  generateMaze(game.seed)

  local px, py = cellCenter(2, 2)
  game.player = {x = px, y = py, r = 9, speed = 150, history = {}, hurt = 0}
  game.echo = 100
  game.echoMax = 100
  game.rewind = keepStats and clamp(game.rewind or 55, 0, 100) or 55
  game.time = 0
  game.message = "Find memory shards. Echo reveals. Echo also attracts hunters."
  game.messageTimer = 4
  game.exiting = 0

  if not keepStats then
    game.score = 0
    game.health = 3
    game.runTime = 0
  end

  pulses = {}
  particles = {}
  placeThings(game.level)
  revealCircle(px, py, 125, true)
end

local function resetRun()
  game.mute = false
  newLevel(1, false)
  STATE = "playing"
end

local function addPulse(x, y, kind)
  table.insert(pulses, {
    x = x, y = y, r = 8, max = kind == "rewind" and 260 or 520,
    speed = kind == "rewind" and 520 or 360,
    thickness = kind == "rewind" and 18 or 14,
    kind = kind or "echo", life = 1
  })
end

local function enemyHear(x, y, strength)
  for _, e in ipairs(enemies) do
    local d = dist(e.x, e.y, x, y)
    if d < strength then
      e.targetX, e.targetY = x, y
      e.alert = math.max(e.alert, 2.0 + (strength - d) / strength * 2.2)
    end
  end
end

local function fireEcho()
  if game.echo < 24 then
    game.message = "Echo is charging... keep moving."
    game.messageTimer = 1.3
    return
  end
  game.echo = game.echo - 24
  addPulse(game.player.x, game.player.y, "echo")
  enemyHear(game.player.x, game.player.y, 475)
  revealCircle(game.player.x, game.player.y, 145, true)
  playSound("echo")
end

local function rewindPlayer()
  if game.rewind < 100 then
    game.message = "Rewind core is not ready."
    game.messageTimer = 1.2
    return
  end
  local hist = game.player.history
  if #hist < 10 then return end
  local old = hist[1]
  game.player.x, game.player.y = old.x, old.y
  game.player.hurt = 0
  game.rewind = 0
  game.message = "Rewound 3 seconds. Hunters are stunned."
  game.messageTimer = 1.8
  for _, e in ipairs(enemies) do e.stun = math.max(e.stun, 1.25) end
  addPulse(game.player.x, game.player.y, "rewind")
  playSound("rewind")
end

local function updateVisibility(dt)
  for y = 1, MAP_H do
    for x = 1, MAP_W do
      local c = map[y][x]
      c.visible = false
      c.echo = math.max(0, c.echo - dt * 1.5)
    end
  end
  revealCircle(game.player.x, game.player.y, 105, true)
end

local function updatePlayer(dt)
  local p = game.player
  local dx, dy = 0, 0
  if love.keyboard.isDown("w") or love.keyboard.isDown("up") then dy = dy - 1 end
  if love.keyboard.isDown("s") or love.keyboard.isDown("down") then dy = dy + 1 end
  if love.keyboard.isDown("a") or love.keyboard.isDown("left") then dx = dx - 1 end
  if love.keyboard.isDown("d") or love.keyboard.isDown("right") then dx = dx + 1 end
  dx, dy = norm(dx, dy)
  moveCircle(p, dx * p.speed * dt, dy * p.speed * dt, p.r)
  p.hurt = math.max(0, p.hurt - dt)

  game._historyTick = (game._historyTick or 0) + dt
  if game._historyTick >= 0.055 then
    game._historyTick = 0
    table.insert(p.history, {x = p.x, y = p.y})
    while #p.history > 55 do table.remove(p.history, 1) end
  end
end

local function lineClear(ax, ay, bx, by)
  local d = dist(ax, ay, bx, by)
  local steps = math.max(2, math.floor(d / 10))
  for i = 1, steps do
    local t = i / steps
    local x = ax + (bx - ax) * t
    local y = ay + (by - ay) * t
    if isWallAt(x, y) then return false end
  end
  return true
end

local function updateEnemies(dt)
  local p = game.player
  for _, e in ipairs(enemies) do
    e.blink = e.blink + dt * 5
    if e.stun > 0 then
      e.stun = e.stun - dt
    else
      local dPlayer = dist(e.x, e.y, p.x, p.y)
      if dPlayer < 145 and lineClear(e.x, e.y, p.x, p.y) then
        e.targetX, e.targetY = p.x, p.y
        e.alert = math.max(e.alert, 2.6)
      end

      e.alert = math.max(0, e.alert - dt * 0.25)
      if e.alert <= 0.05 and dist(e.x, e.y, e.targetX, e.targetY) < 14 then
        local cx, cy = worldToCell(e.x, e.y)
        local dirs = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {-1, -1}, {1, -1}, {-1, 1}}
        shuffle(dirs)
        for _, dir in ipairs(dirs) do
          local nx, ny = cx + dir[1] * love.math.random(2, 5), cy + dir[2] * love.math.random(2, 5)
          if inBounds(nx, ny) and not isWallCell(nx, ny) then
            e.targetX, e.targetY = cellCenter(nx, ny)
            break
          end
        end
      end

      local dx, dy = norm(e.targetX - e.x, e.targetY - e.y)
      local speed = e.speed * (e.alert > 0.4 and 1.55 or 0.72)
      moveCircle(e, dx * speed * dt, dy * speed * dt, e.r)
    end

    if dist(e.x, e.y, p.x, p.y) < e.r + p.r + 3 and p.hurt <= 0 then
      game.health = game.health - 1
      p.hurt = 1.1
      e.stun = 0.35
      local awayX, awayY = norm(p.x - e.x, p.y - e.y)
      moveCircle(p, awayX * 45, awayY * 45, p.r)
      playSound("hit")
      game.message = "A listener touched you. Health lost."
      game.messageTimer = 1.5
      if game.health <= 0 then
        STATE = "dead"
        playSound("dead")
      end
    end
  end
end

local function updateShards(dt)
  for _, s in ipairs(shards) do
    s.pulse = s.pulse + dt * 3
    if not s.taken and dist(game.player.x, game.player.y, s.x, s.y) < 19 then
      s.taken = true
      game.score = game.score + 100 + game.level * 25
      game.echo = clamp(game.echo + 42, 0, game.echoMax)
      game.rewind = clamp(game.rewind + 18, 0, 100)
      playSound("shard")
      local left = 0
      for _, q in ipairs(shards) do if not q.taken then left = left + 1 end end
      if left == 0 then
        game.message = "Exit unlocked. Follow the violet gate."
        game.messageTimer = 3
        revealCircle(game.exit.x, game.exit.y, 120, true)
        addPulse(game.exit.x, game.exit.y, "rewind")
      else
        game.message = left .. " shard" .. (left == 1 and "" or "s") .. " left."
        game.messageTimer = 1.25
      end
    end
  end
end

local function allShardsTaken()
  for _, s in ipairs(shards) do
    if not s.taken then return false end
  end
  return true
end

local function updateExit(dt)
  if allShardsTaken() then
    revealCircle(game.exit.x, game.exit.y, 82, true)
    if dist(game.player.x, game.player.y, game.exit.x, game.exit.y) < 24 then
      game.exiting = game.exiting + dt
      if game.exiting > 0.35 then
        game.score = game.score + 350 + game.level * 80 + math.floor(game.echo)
        if game.level >= 3 then
          STATE = "won"
          playSound("win")
        else
          local oldScore, oldHealth, oldRewind, oldMute = game.score, game.health, game.rewind, game.mute
          newLevel(game.level + 1, true)
          game.score, game.health, game.rewind, game.mute = oldScore, oldHealth, oldRewind, oldMute
          game.message = "Layer " .. game.level .. " loaded. The maze is listening harder."
          game.messageTimer = 3
          playSound("level")
        end
      end
    else
      game.exiting = 0
    end
  end
end

local function updatePulses(dt)
  for i = #pulses, 1, -1 do
    local p = pulses[i]
    p.r = p.r + p.speed * dt
    p.life = 1 - p.r / p.max
    revealRing(p.x, p.y, p.r, p.thickness)
    if p.r >= p.max then
      table.remove(pulses, i)
    end
  end
end

local function updateParticles(dt)
  for i = #particles, 1, -1 do
    local p = particles[i]
    p.life = p.life - dt
    p.x = p.x + p.vx * dt
    p.y = p.y + p.vy * dt
    p.vx = p.vx * (1 - 1.4 * dt)
    p.vy = p.vy * (1 - 1.4 * dt)
    if p.life <= 0 then table.remove(particles, i) end
  end
end

local function updateStars(dt)
  for _, s in ipairs(stars) do
    s.tw = s.tw + dt * s.spd
  end
end

function love.load()
  love.graphics.setDefaultFilter("nearest", "nearest")
  fonts.big = love.graphics.newFont(38)
  fonts.medium = love.graphics.newFont(18)
  fonts.small = love.graphics.newFont(12)
  fonts.tiny = love.graphics.newFont(10)

  sounds.echo = makeTone(660, 0.16, 0.22, "sine")
  sounds.shard = makeTone(880, 0.11, 0.25, "sine")
  sounds.hit = makeTone(130, 0.18, 0.30, "square")
  sounds.rewind = makeTone(330, 0.28, 0.22, "sine")
  sounds.level = makeTone(510, 0.22, 0.23, "sine")
  sounds.win = makeTone(990, 0.45, 0.20, "sine")
  sounds.dead = makeTone(90, 0.5, 0.25, "noise")

  createStars()
end

function love.update(dt)
  dt = math.min(dt, 1 / 30)
  updateStars(dt)
  if STATE ~= "playing" then return end

  game.time = game.time + dt
  game.runTime = (game.runTime or 0) + dt
  game.echo = clamp(game.echo + dt * 18, 0, game.echoMax)
  game.rewind = clamp(game.rewind + dt * 6.5, 0, 100)
  game.messageTimer = math.max(0, game.messageTimer - dt)

  updateVisibility(dt)
  updatePlayer(dt)
  updatePulses(dt)
  updateEnemies(dt)
  updateShards(dt)
  updateExit(dt)
  updateParticles(dt)
end

local function drawBar(x, y, w, h, ratio, label)
  love.graphics.setColor(rgb(22, 27, 39, 0.9))
  love.graphics.rectangle("fill", x, y, w, h, 5, 5)
  love.graphics.setColor(rgb(74, 220, 255, 0.85))
  love.graphics.rectangle("fill", x + 2, y + 2, (w - 4) * clamp(ratio, 0, 1), h - 4, 4, 4)
  love.graphics.setColor(1, 1, 1, 0.9)
  love.graphics.setFont(fonts.tiny)
  love.graphics.print(label, x + 7, y + 4)
end

local function drawBackground()
  love.graphics.setColor(rgb(5, 8, 16, 1))
  love.graphics.rectangle("fill", 0, 0, 1024, 768)
  for _, s in ipairs(stars) do
    local a = 0.18 + math.sin(s.tw) * 0.08
    love.graphics.setColor(0.4, 0.75, 1, a)
    love.graphics.circle("fill", s.x, s.y, s.r)
  end
end

local function drawMap()
  love.graphics.setLineWidth(1)
  for y = 1, MAP_H do
    for x = 1, MAP_W do
      local c = map[y][x]
      local px = OFFSET_X + (x - 1) * TILE
      local py = OFFSET_Y + (y - 1) * TILE
      if c.discovered then
        if c.wall then
          local glow = c.echo
          if c.visible then
            love.graphics.setColor(0.15 + glow * 0.15, 0.34 + glow * 0.25, 0.52 + glow * 0.3, 1)
          else
            love.graphics.setColor(rgb(21, 37, 53, 1))
          end
          love.graphics.rectangle("fill", px, py, TILE - 1, TILE - 1, 3, 3)
        else
          if c.visible then
            love.graphics.setColor(rgb(12, 28, 42, 1))
          else
            love.graphics.setColor(rgb(8, 14, 24, 1))
          end
          love.graphics.rectangle("fill", px, py, TILE - 1, TILE - 1)
          if c.echo > 0 then
            love.graphics.setColor(0.1, 0.85, 1, c.echo * 0.16)
            love.graphics.rectangle("fill", px + 4, py + 4, TILE - 9, TILE - 9, 4, 4)
          end
        end
      else
        love.graphics.setColor(rgb(2, 4, 9, 1))
        love.graphics.rectangle("fill", px, py, TILE - 1, TILE - 1)
      end
    end
  end

  love.graphics.setColor(0.05, 0.65, 0.95, 0.18)
  love.graphics.rectangle("line", OFFSET_X - 1, OFFSET_Y - 1, WORLD_W + 2, WORLD_H + 2)
end

local function drawShards()
  for _, s in ipairs(shards) do
    if not s.taken then
      local c = cellAt(s.cx, s.cy)
      if c and c.discovered then
        local a = c.visible and 1 or 0.34
        local r = 8 + math.sin(s.pulse) * 2
        love.graphics.push()
        love.graphics.translate(s.x, s.y)
        love.graphics.rotate(s.pulse * 0.4)
        love.graphics.setColor(0.4, 1, 0.85, a)
        love.graphics.polygon("fill", 0, -r, r * 0.72, 0, 0, r, -r * 0.72, 0)
        love.graphics.setColor(1, 1, 1, a * 0.55)
        love.graphics.polygon("line", 0, -r, r * 0.72, 0, 0, r, -r * 0.72, 0)
        love.graphics.pop()
      end
    end
  end
end

local function drawExit()
  local e = game.exit
  if not e then return end
  local c = cellAt(e.cx, e.cy)
  if not (c and c.discovered) then return end
  local unlocked = allShardsTaken()
  local t = love.timer.getTime()
  local a = unlocked and (0.65 + math.sin(t * 4) * 0.2) or 0.18
  love.graphics.setColor(unlocked and 0.75 or 0.25, 0.3, unlocked and 1 or 0.4, a)
  love.graphics.circle("fill", e.x, e.y, 18 + math.sin(t * 5) * 2)
  love.graphics.setColor(1, 1, 1, unlocked and 0.75 or 0.22)
  love.graphics.circle("line", e.x, e.y, 24)
  love.graphics.circle("line", e.x, e.y, 31)
end

local function drawEnemies()
  for _, e in ipairs(enemies) do
    local cx, cy = worldToCell(e.x, e.y)
    local c = cellAt(cx, cy)
    local seen = c and c.discovered
    if seen then
      local vis = c.visible
      local alpha = vis and 1 or 0.25
      if e.stun > 0 then
        love.graphics.setColor(0.4, 0.85, 1, alpha)
      elseif e.alert > 0.4 then
        love.graphics.setColor(1, 0.12, 0.25, alpha)
      else
        love.graphics.setColor(1, 0.42, 0.18, alpha)
      end
      love.graphics.circle("fill", e.x, e.y, e.r + math.sin(e.blink) * 1.5)
      love.graphics.setColor(0, 0, 0, alpha * 0.55)
      love.graphics.circle("fill", e.x - 3, e.y - 1, 2)
      love.graphics.circle("fill", e.x + 3, e.y - 1, 2)
      if e.alert > 0.4 then
        love.graphics.setColor(1, 0.1, 0.2, 0.18 * alpha)
        love.graphics.circle("line", e.x, e.y, 34 + math.sin(e.blink) * 3)
      end
    end
  end
end

local function drawPlayer()
  local p = game.player

  for i, h in ipairs(p.history) do
    if i % 5 == 0 then
      local a = i / #p.history * 0.18
      love.graphics.setColor(0.3, 0.8, 1, a)
      love.graphics.circle("fill", h.x, h.y, 4)
    end
  end

  local pulse = math.sin(love.timer.getTime() * 8)
  if p.hurt > 0 then love.graphics.setColor(1, 0.2, 0.2, 1) else love.graphics.setColor(0.9, 1, 1, 1) end
  love.graphics.circle("fill", p.x, p.y, p.r + pulse)
  love.graphics.setColor(0.1, 0.9, 1, 0.42)
  love.graphics.circle("line", p.x, p.y, 18 + pulse * 2)
  love.graphics.setColor(1, 1, 1, 0.9)
  love.graphics.circle("fill", p.x + 3, p.y - 3, 2)
end

local function drawPulses()
  love.graphics.setLineWidth(2)
  for _, p in ipairs(pulses) do
    if p.kind == "rewind" then
      love.graphics.setColor(0.75, 0.25, 1, p.life * 0.7)
    else
      love.graphics.setColor(0.1, 0.85, 1, p.life * 0.72)
    end
    love.graphics.circle("line", p.x, p.y, p.r)
    love.graphics.setColor(1, 1, 1, p.life * 0.14)
    love.graphics.circle("line", p.x, p.y, math.max(0, p.r - p.thickness))
  end
  love.graphics.setLineWidth(1)
end

local function drawParticles()
  for _, p in ipairs(particles) do
    local a = p.life / p.maxLife
    love.graphics.setColor(0.25, 0.9, 1, a)
    love.graphics.circle("fill", p.x, p.y, p.size)
  end
end

local function drawHUD()
  love.graphics.setFont(fonts.medium)
  love.graphics.setColor(1, 1, 1, 0.95)
  love.graphics.print("ECHO CARTOGRAPHER", 50, 24)
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.78, 0.88, 1, 0.9)
  love.graphics.print("Layer " .. game.level .. "   Score " .. game.score .. "   Health " .. game.health, 50, 55)

  drawBar(330, 28, 185, 22, game.echo / game.echoMax, "SPACE Echo")
  drawBar(530, 28, 185, 22, game.rewind / 100, "R Rewind")

  local left = 0
  for _, s in ipairs(shards) do if not s.taken then left = left + 1 end end
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.75, 1, 0.88, 0.95)
  love.graphics.print("Shards: " .. (game.totalShards - left) .. "/" .. game.totalShards, 735, 33)

  if game.messageTimer > 0 then
    love.graphics.setColor(1, 1, 1, math.min(1, game.messageTimer))
    love.graphics.printf(game.message, 260, 80, 520, "center")
  end

  love.graphics.setColor(1, 1, 1, 0.42)
  love.graphics.setFont(fonts.tiny)
  love.graphics.print("WASD/Arrows move  |  Space echo  |  R rewind  |  M mute  |  Esc pause", 50, 744)
end

local function drawMenu()
  drawBackground()
  love.graphics.setFont(fonts.big)
  love.graphics.setColor(0.78, 0.98, 1, 1)
  love.graphics.printf("ECHO CARTOGRAPHER", 0, 125, 1024, "center")
  love.graphics.setFont(fonts.medium)
  love.graphics.setColor(1, 1, 1, 0.82)
  love.graphics.printf("A roguelite stealth maze where your only map is sound.", 0, 185, 1024, "center")

  love.graphics.setFont(fonts.small)
  love.graphics.setColor(0.8, 0.9, 1, 0.86)
  local text = table.concat({
    "You are a lost cartographer drone inside a living maze.",
    "Darkness hides walls, crystals, exits, and hunters.",
    "Press SPACE to send an echo wave that reveals the world.",
    "But every echo is loud. The hunters will hear you.",
    "Collect every memory shard, unlock the violet gate, survive 3 layers.",
    "Use R to rewind your position when the rewind core is full."
  }, "\n")
  love.graphics.printf(text, 242, 250, 540, "center")

  love.graphics.setFont(fonts.medium)
  love.graphics.setColor(0.48, 1, 0.88, 1)
  love.graphics.printf("Press ENTER to start", 0, 485, 1024, "center")
  love.graphics.setFont(fonts.small)
  love.graphics.setColor(1, 1, 1, 0.52)
  love.graphics.printf("Made with pure Lua + LÖVE. No assets. No libraries. Hack it freely.", 0, 535, 1024, "center")
end

local function drawPause()
  love.graphics.setColor(0, 0, 0, 0.62)
  love.graphics.rectangle("fill", 0, 0, 1024, 768)
  love.graphics.setFont(fonts.big)
  love.graphics.setColor(1, 1, 1, 0.95)
  love.graphics.printf("PAUSED", 0, 285, 1024, "center")
  love.graphics.setFont(fonts.medium)
  love.graphics.printf("Press ESC to resume", 0, 340, 1024, "center")
end

local function drawEnd(title, subtitle)
  drawBackground()
  love.graphics.setFont(fonts.big)
  love.graphics.setColor(0.84, 1, 0.96, 1)
  love.graphics.printf(title, 0, 190, 1024, "center")
  love.graphics.setFont(fonts.medium)
  love.graphics.setColor(1, 1, 1, 0.85)
  love.graphics.printf(subtitle, 220, 270, 584, "center")
  love.graphics.setFont(fonts.medium)
  love.graphics.setColor(0.5, 1, 0.9, 0.95)
  love.graphics.printf("Final score: " .. (game.score or 0), 0, 360, 1024, "center")
  love.graphics.setColor(1, 1, 1, 0.58)
  love.graphics.printf("Press ENTER to play again", 0, 430, 1024, "center")
end

function love.draw()
  if STATE == "menu" then
    drawMenu()
    return
  end

  if STATE == "dead" then
    drawEnd("SIGNAL LOST", "The maze learned your rhythm. Next run, make your echoes count.")
    return
  end

  if STATE == "won" then
    drawEnd("MAP RESTORED", "You escaped through 3 layers and turned darkness into memory.")
    return
  end

  drawBackground()
  drawMap()
  drawExit()
  drawShards()
  drawEnemies()
  drawPlayer()
  drawPulses()
  drawParticles()
  drawHUD()

  if STATE == "paused" then drawPause() end
end

function love.keypressed(key)
  keys[key] = true
  if key == "return" or key == "kpenter" then
    if STATE == "menu" or STATE == "dead" or STATE == "won" then resetRun() end
  elseif key == "escape" then
    if STATE == "playing" then STATE = "paused" elseif STATE == "paused" then STATE = "playing" end
  elseif STATE == "playing" and key == "space" then
    fireEcho()
  elseif STATE == "playing" and key == "r" then
    rewindPlayer()
  elseif key == "m" then
    game.mute = not game.mute
  end
end

function love.keyreleased(key)
  keys[key] = nil
end
