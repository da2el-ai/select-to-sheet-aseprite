-- select-to-sheet.lua
-- 選んだレイヤー（タイムラインの範囲選択）の、キャンバスの選択範囲の部分を切り出し、
-- スプライトシートとして PNG で保存する
-- 対象: Aseprite v1.3.18.6

-- 範囲の決め方。Select: キャンバスの選択範囲 / Slice: スライスの範囲
local MODE_OPTIONS = { "Select", "Slice" }
local SHEET_OPTIONS = { "frame", "layer", "frame & layer" }
local HORIZONTAL_OPTIONS = { "Layers", "Frames" }
-- 非表示レイヤーの扱い。Skip: 飛ばす / Blank: 透明なコマにする / Show: 表示して書き出す
local HIDDEN_OPTIONS = { "Skip", "Blank", "Show" }
local DEFAULTS = { mode = "Select", slice = "", sheet = "frame & layer", horizontal = "Layers", hidden = "Skip" }
local CONFIG_NAME = "select-to-sheet.ini"

-- ----------------------------------------
-- 設定ファイル（前回の値）
-- ----------------------------------------

local function configPath()
  return app.fs.joinPath(app.fs.userConfigPath, CONFIG_NAME)
end

-- 値が選択肢に含まれているか
local function contains(list, value)
  for _, v in ipairs(list) do
    if v == value then return true end
  end
  return false
end

-- 前回の値を読む。読めないときや値がおかしいときは初期値を使う
local function loadConfig()
  local config = {
    mode = DEFAULTS.mode,
    slice = DEFAULTS.slice,
    sheet = DEFAULTS.sheet,
    horizontal = DEFAULTS.horizontal,
    hidden = DEFAULTS.hidden,
  }
  local f = io.open(configPath(), "r")
  if not f then return config end
  for line in f:lines() do
    local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if key == "mode" and contains(MODE_OPTIONS, value) then
      config.mode = value
    elseif key == "slice" and value then
      -- スライス名はスプライトごとに違うので、ここでは確かめない
      config.slice = value
    elseif key == "sheet" and contains(SHEET_OPTIONS, value) then
      config.sheet = value
    elseif key == "horizontal" and contains(HORIZONTAL_OPTIONS, value) then
      config.horizontal = value
    elseif key == "hidden" and contains(HIDDEN_OPTIONS, value) then
      config.hidden = value
    end
  end
  f:close()
  return config
end

-- 今回の値を保存する。失敗してもシートの保存には影響させない
local function saveConfig(config)
  local f = io.open(configPath(), "w")
  if not f then return end
  f:write("mode=" .. config.mode .. "\n")
  f:write("slice=" .. config.slice .. "\n")
  f:write("sheet=" .. config.sheet .. "\n")
  f:write("horizontal=" .. config.horizontal .. "\n")
  f:write("hidden=" .. config.hidden .. "\n")
  f:close()
end

-- ----------------------------------------
-- スライス
-- ----------------------------------------

-- 名前を比べるための区切り。数字の並びと、それ以外の並びに分ける
local function splitName(name)
  local parts = {}
  for digits, text in name:lower():gmatch("(%d*)(%D*)") do
    if digits ~= "" then table.insert(parts, tonumber(digits)) end
    if text ~= "" then table.insert(parts, text) end
  end
  return parts
end

-- 名前順の比較（大文字小文字を区別しない。数字は数値として比べる）
-- a < b なら -1、a > b なら 1、同じなら 0
local function compareNames(a, b)
  local pa, pb = splitName(a), splitName(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i], pb[i]
    if x == nil then return -1 end
    if y == nil then return 1 end
    if type(x) ~= type(y) then
      -- 数字を文字より先にする
      return type(x) == "number" and -1 or 1
    end
    if x ~= y then return x < y and -1 or 1 end
  end
  return 0
end

-- スプライトのスライスを名前順に並べて返す
-- 戻り値の各要素は { label = 一覧に出す名前, slice = スライス }
-- 同じ名前が複数あるときは、2つ目から「name (2)」のように番号を付ける
local function getSlices(sprite)
  local list = {}
  for i, slice in ipairs(sprite.slices) do
    table.insert(list, { name = slice.name, index = i, slice = slice })
  end
  table.sort(list, function(a, b)
    local c = compareNames(a.name, b.name)
    if c ~= 0 then return c < 0 end
    -- 大文字小文字だけ違う名前や同じ名前は、元の名前、スプライト上の順で並べる
    if a.name ~= b.name then return a.name < b.name end
    return a.index < b.index
  end)
  local counts = {}
  local result = {}
  for _, item in ipairs(list) do
    counts[item.name] = (counts[item.name] or 0) + 1
    local label = item.name
    if counts[item.name] > 1 then
      label = string.format("%s (%d)", item.name, counts[item.name])
    end
    table.insert(result, { label = label, slice = item.slice })
  end
  return result
end

-- ----------------------------------------
-- レイヤーの扱い
-- ----------------------------------------

-- 注意: Aseprite の Layer は取り出すたびに別の Lua オブジェクトになるので、
-- 表のキーには使えない。同じレイヤーかどうかは == で比べる

-- layer が list に含まれているか
local function containsLayer(list, layer)
  for _, l in ipairs(list) do
    if l == layer then return true end
  end
  return false
end

-- タイムラインで選ばれているレイヤーを返す（範囲選択がなければ今のレイヤー）
local function getSelectedLayers()
  local selected = {}
  for _, layer in ipairs(app.range.layers) do
    table.insert(selected, layer)
  end
  if #selected == 0 and app.layer then
    table.insert(selected, app.layer)
  end
  return selected
end

-- タイムラインで選ばれているフレーム番号を、小さい順に返す（範囲選択がなければ今のフレーム）
local function getSelectedFrames()
  local selected = {}
  for _, frame in ipairs(app.range.frames) do
    table.insert(selected, frame.frameNumber)
  end
  if #selected == 0 then
    table.insert(selected, app.frame and app.frame.frameNumber or 1)
  end
  table.sort(selected)
  return selected
end

-- 対象のレイヤーを、下のレイヤーから順に返す
-- 戻り値の各要素は { layer = レイヤー, blank = 透明なコマにするか, force = 非表示でも描くか }
-- hidden（非表示レイヤーの扱い）ごとの動き:
--   Skip : 非表示のレイヤーと、親のグループが非表示のレイヤーは飛ばす
--   Blank: どちらも透明なコマにする
--   Show : レイヤー自身が非表示なら、表示して書き出す
--          親のグループが非表示なら透明なコマにする（コマ数を選んだ数とそろえるため）
-- 親のグループも選ばれているレイヤーは飛ばす（二重に描かないため）
local function getTargetLayers(sprite, selected, hidden)
  local result = {}
  -- スプライトのレイヤーを下から順にたどる（sprite.layers は下から並んでいる）
  local function walk(layers, parentHidden)
    for _, layer in ipairs(layers) do
      if containsLayer(selected, layer) then
        -- 選ばれたレイヤー（グループならその中身はたどらない）
        local selfHidden = not layer.isVisible
        if parentHidden then
          if hidden ~= "Skip" then
            table.insert(result, { layer = layer, blank = true })
          end
        elseif selfHidden then
          if hidden == "Blank" then
            table.insert(result, { layer = layer, blank = true })
          elseif hidden == "Show" then
            table.insert(result, { layer = layer, force = true })
          end
        else
          table.insert(result, { layer = layer })
        end
      elseif layer.isGroup then
        walk(layer.layers, parentHidden or not layer.isVisible)
      end
    end
  end
  walk(sprite.layers, false)
  return result
end

-- ----------------------------------------
-- 描画
-- ----------------------------------------

-- セルの画像を RGB に変換する（RGB のときはそのまま返す）
local function toRgb(image, sprite, layer)
  if image.colorMode == ColorMode.RGB then return image end

  local pc = app.pixelColor
  local result = Image(image.width, image.height, ColorMode.RGB)
  if image.colorMode == ColorMode.GRAY then
    for it in image:pixels() do
      local v = it()
      local g = pc.grayaV(v)
      result:drawPixel(it.x, it.y, pc.rgba(g, g, g, pc.grayaA(v)))
    end
  elseif image.colorMode == ColorMode.INDEXED then
    local palette = sprite.palettes[1]
    local transparent = sprite.transparentColor
    for it in image:pixels() do
      local index = it()
      -- 背景レイヤー以外では、透明色のインデックスは透明にする
      if (index ~= transparent or layer.isBackground) and index < #palette then
        local c = palette:getColor(index)
        result:drawPixel(it.x, it.y, pc.rgba(c.red, c.green, c.blue, c.alpha))
      end
    end
  end
  return result
end

-- タイルマップのセルを、タイルを並べた画像にする（タイルの反転フラグは扱わない）
local function renderTilemap(cel, layer, sprite)
  local tileset = layer.tileset
  local tileSize = tileset.grid.tileSize
  local map = cel.image
  local result = Image(map.width * tileSize.width, map.height * tileSize.height, sprite.colorMode)
  for it in map:pixels() do
    local index = app.pixelColor.tileI(it())
    if index > 0 then
      local tile = tileset:getTile(index)
      if tile then
        result:drawImage(tile, Point(it.x * tileSize.width, it.y * tileSize.height))
      end
    end
  end
  return result
end

-- 1つのレイヤーを target に描く。rect はスプライト上の切り出し範囲
-- force が true なら、レイヤー自身が非表示でも描く（グループの中の非表示レイヤーは描かない）
local function renderLayer(layer, frame, target, rect, sprite, force)
  if not layer.isVisible and not force then return end

  if layer.isGroup then
    -- グループは中身を合成してから、グループの不透明度とブレンドモードで重ねる
    local buffer = Image(rect.width, rect.height, ColorMode.RGB)
    for _, child in ipairs(layer.layers) do
      renderLayer(child, frame, buffer, rect, sprite, false)
    end
    target:drawImage(buffer, Point(0, 0), layer.opacity, layer.blendMode)
    return
  end

  if not layer.isImage then return end
  local cel = layer:cel(frame)
  if not cel then return end

  local image
  if layer.isTilemap then
    image = renderTilemap(cel, layer, sprite)
  else
    image = cel.image
  end
  image = toRgb(image, sprite, layer)

  -- 背景レイヤーは不透明度を持たないので、常に 255 として扱う
  local layerOpacity = layer.isBackground and 255 or layer.opacity
  local opacity = math.floor(cel.opacity * layerOpacity / 255 + 0.5)
  local pos = Point(cel.position.x - rect.x, cel.position.y - rect.y)
  target:drawImage(image, pos, opacity, layer.blendMode)
end

-- 選択範囲の外にあるピクセルの位置を集める（矩形の選択範囲なら空になる）
local function buildOutsideList(selection, rect)
  local outside = {}
  if selection.isEmpty then return outside end
  for y = 0, rect.height - 1 do
    for x = 0, rect.width - 1 do
      if not selection:contains(rect.x + x, rect.y + y) then
        table.insert(outside, { x, y })
      end
    end
  end
  return outside
end

-- 1コマを作る。targets（getTargetLayers の要素）を下から順に重ね、選択範囲の外を透明にする
-- blank の要素は描かない（透明なまま）
local function renderCell(targets, frame, rect, sprite, outside)
  local cell = Image(rect.width, rect.height, ColorMode.RGB)
  for _, t in ipairs(targets) do
    if not t.blank then
      renderLayer(t.layer, frame, cell, rect, sprite, t.force)
    end
  end
  for _, p in ipairs(outside) do
    cell:drawPixel(p[1], p[2], 0)
  end
  return cell
end

-- ----------------------------------------
-- メイン
-- ----------------------------------------

local function defaultOutput(sprite)
  local dir = app.fs.filePath(sprite.filename)
  local title = app.fs.fileTitle(sprite.filename)
  if title == "" then title = "sprite" end
  local name = title .. "_sheet.png"
  if dir == "" then return name end
  return app.fs.joinPath(dir, name)
end

local function main()
  local sprite = app.sprite
  if not sprite then
    app.alert("スプライトを開いてください")
    return
  end

  local selected = getSelectedLayers()
  local selectedFrames = getSelectedFrames()
  if #selected == 0 then
    app.alert("レイヤーが選ばれていません")
    return
  end

  -- ダイアログ
  local config = loadConfig()
  local slices = getSlices(sprite)
  local sliceLabels = {}
  for _, s in ipairs(slices) do
    table.insert(sliceLabels, s.label)
  end
  local hasSlices = #slices > 0
  -- スライスがないときは Select に固定する
  local initialMode = hasSlices and config.mode or "Select"
  -- 前回のスライスがあればそれを、なければ一番上を選ぶ
  local initialSlice = sliceLabels[1]
  if contains(sliceLabels, config.slice) then
    initialSlice = config.slice
  end

  local dlg = Dialog { title = "Select to Sheet" }
  dlg:combobox {
    id = "mode",
    label = "Mode",
    option = initialMode,
    options = MODE_OPTIONS,
    enabled = hasSlices,
    onchange = function()
      dlg:modify { id = "slice", enabled = (hasSlices and dlg.data.mode == "Slice") }
    end,
  }
  dlg:combobox {
    id = "slice",
    label = "Slice",
    option = initialSlice,
    options = sliceLabels,
    enabled = (hasSlices and initialMode == "Slice"),
  }
  dlg:combobox {
    id = "sheet",
    label = "Sheet",
    option = config.sheet,
    options = SHEET_OPTIONS,
    onchange = function()
      dlg:modify { id = "horizontal", enabled = (dlg.data.sheet == "frame & layer") }
    end,
  }
  dlg:combobox {
    id = "horizontal",
    label = "Horizontal",
    option = config.horizontal,
    options = HORIZONTAL_OPTIONS,
    enabled = (config.sheet == "frame & layer"),
  }
  dlg:combobox {
    id = "hidden",
    label = "Hidden",
    option = config.hidden,
    options = HIDDEN_OPTIONS,
  }
  dlg:file {
    id = "output",
    label = "Output",
    save = true,
    filename = defaultOutput(sprite),
    filetypes = { "png" },
  }
  dlg:button { id = "ok", text = "OK", focus = true }
  dlg:button { id = "cancel", text = "Cancel" }
  dlg:show()

  local data = dlg.data
  if not data.ok then return end

  -- スライスがないときは Mode と Slice を選べないので、前回の値をそのまま残す
  saveConfig({
    mode = hasSlices and data.mode or config.mode,
    slice = hasSlices and data.slice or config.slice,
    sheet = data.sheet,
    horizontal = data.horizontal,
    hidden = data.hidden,
  })

  -- 1コマの範囲
  --   Select: 選択範囲の外接矩形。なければキャンバス全体
  --   Slice : スライスの範囲（フレームごとのキーは扱わず slice.bounds を使う）
  local selection = sprite.selection
  local rect
  local useSlice = hasSlices and data.mode == "Slice"
  if useSlice then
    local slice
    for _, s in ipairs(slices) do
      if s.label == data.slice then slice = s.slice end
    end
    if not slice then
      app.alert("スライスが見つかりません")
      return
    end
    rect = Rectangle(slice.bounds):intersect(sprite.bounds)
    if rect.isEmpty then
      app.alert("スライスがキャンバスの外にあります")
      return
    end
  else
    if selection.isEmpty then
      rect = Rectangle(sprite.bounds)
    else
      rect = selection.bounds:intersect(sprite.bounds)
    end
    if rect.isEmpty then
      app.alert("選択範囲がキャンバスの外にあります")
      return
    end
  end

  local targets = getTargetLayers(sprite, selected, data.hidden)
  if #targets == 0 then
    app.alert("表示されているレイヤーが選ばれていません")
    return
  end

  local output = data.output
  if output == nil or output == "" then
    app.alert("Output を指定してください")
    return
  end
  if app.fs.fileExtension(output):lower() ~= "png" then
    output = output .. ".png"
  end
  if app.fs.isFile(output) then
    local answer = app.alert {
      title = "Select to Sheet",
      text = { "ファイルがすでにあります。上書きしますか？", output },
      buttons = { "上書き", "キャンセル" },
    }
    if answer ~= 1 then return end
  end

  -- コマの並びを決める。cells[i] = { col, row, targets, frame }
  local cells = {}
  local cols, rows
  local frameCount = #selectedFrames

  if data.sheet == "frame & layer" then
    -- i: シート上の位置、fi: 実際のフレーム番号
    for i, fi in ipairs(selectedFrames) do
      for li, t in ipairs(targets) do
        if data.horizontal == "Layers" then
          table.insert(cells, { li - 1, i - 1, { t }, fi })
        else
          table.insert(cells, { i - 1, li - 1, { t }, fi })
        end
      end
    end
    if data.horizontal == "Layers" then
      cols, rows = #targets, frameCount
    else
      cols, rows = frameCount, #targets
    end
  elseif data.sheet == "layer" then
    local fi = app.frame and app.frame.frameNumber or 1
    for li, t in ipairs(targets) do
      table.insert(cells, { li - 1, 0, { t }, fi })
    end
    cols, rows = #targets, 1
  else -- frame
    for i, fi in ipairs(selectedFrames) do
      table.insert(cells, { i - 1, 0, targets, fi })
    end
    cols, rows = frameCount, 1
  end

  -- シートを組み立てて保存する
  -- スライスは矩形なので、範囲外を透明にする処理はいらない
  local outside = useSlice and {} or buildOutsideList(selection, rect)
  local sheet = Image(rect.width * cols, rect.height * rows, ColorMode.RGB)
  for _, c in ipairs(cells) do
    local cell = renderCell(c[3], c[4], rect, sprite, outside)
    sheet:drawImage(cell, Point(c[1] * rect.width, c[2] * rect.height))
  end

  sheet:saveAs(output)
  app.alert {
    title = "Select to Sheet",
    text = { "保存しました", output, string.format("%d x %d（%d 列 × %d 行）", sheet.width, sheet.height, cols, rows) },
  }
end

main()
