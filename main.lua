-- Everything 搜索动作入口。
-- 流程：取词（剪贴板 / 框选 OCR / 手输）→ 清洗多行 → 组装 Everything 命令行 →
-- 复用已运行实例或启动随包副本（exe 旁有 Everything.ini 即便携模式，索引/配置写在同一目录）。

local function fail(code, message_key, hint_key)
  error({
    code = code,
    message = ctx.t(message_key),
    hint = hint_key and ctx.t(hint_key) or nil,
  }, 0)
end

-- 返回 (是否已在运行, 程序是否可解析)。随包副本被改动/删除时宿主解析失败，
-- path 为 nil；这属于「程序不可用」，与「装了但没启动」要给出不同提示。
-- 注意：宿主把 JSON null 映射成 light userdata 哨兵，`path == nil` 永远不成立，
-- 必须用 type 判定。
local function program_state()
  local ok, info = pcall(ctx.process.inspect, "everything")
  if ok and type(info) == "table" then
    return info.running == true, type(info.path) == "string"
  end
  return false, false
end

local function from_clipboard()
  local ok, text = pcall(ctx.clipboard.read, "text")
  if not ok then
    fail("A500_ACTION_FAILED", "error.clipboard")
  end
  return text
end

local function from_ocr()
  local picked, grab = pcall(ctx.capture.pick_region, { hint = ctx.t("hint.select") })
  if not picked then
    if type(grab) == "table" and grab.code == "A502_CANCELLED" then
      error(grab, 0)
    end
    fail("A500_ACTION_FAILED", "error.capture")
  end
  local recognized, ocr = pcall(ctx.ocr.recognize, grab.asset, { min_score = 0.6 })
  if not recognized then
    fail("A500_ACTION_FAILED", "error.capture")
  end
  local blocks = ocr.blocks or {}
  table.sort(blocks, function(a, b)
    local ay = a.box and a.box.y or 0
    local by = b.box and b.box.y or 0
    if ay ~= by then
      return ay < by
    end
    local ax = a.box and a.box.x or 0
    local bx = b.box and b.box.x or 0
    return ax < bx
  end)
  local lines = {}
  for _, block in ipairs(blocks) do
    local text = block.text or ""
    if text ~= "" then
      table.insert(lines, text)
    end
  end
  return table.concat(lines, "\n")
end

local function from_manual()
  local submitted, values = pcall(ctx.ui.form, {
    title = ctx.t("form.title"),
    fields = {
      query = { type = "string", default = "" },
    },
  })
  if not submitted then
    if type(values) == "table" and values.code == "A502_CANCELLED" then
      error(values, 0)
    end
    fail("A500_ACTION_FAILED", "error.capture")
  end
  return values and values.query or ""
end

-- 去控制字符、合并空白；返回非空行数组。
local function clean_lines(text)
  local lines = {}
  for line in string.gmatch(text or "", "[^\r\n]+") do
    line = line:gsub("[%z\1-\8\11\12\14-\31\127]", "")
    line = line:gsub("%s+", " ")
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" then
      table.insert(lines, line)
    end
  end
  return lines
end

local function build_query(lines)
  local mode = ctx.options.multi_line or "and"
  if mode == "first" then
    lines = { lines[1] }
  end
  -- Everything 的 -search 只取「紧跟的一个」命令行参数（Delphi ParamStr 解析）：
  -- 参数内出现成对引号会把后半截当作文件列表，实测弹「无法打开文件列表」；
  -- 反斜杠转义又会被拆成 \invoice 这类路径搜索。所以这里一律输出纯文本搜索串，
  -- 由 Everything 按默认 AND 语义逐词匹配。
  for index, line in ipairs(lines) do
    lines[index] = line:gsub('"', " ")
  end
  local separator = mode == "or" and " | " or " "
  return table.concat(lines, separator)
end

local function build_args(query)
  -- 不能传 -noapp-data：英文版 1.4.1.1032 实测该开关会让进程写完 ini 后立即 exit 0
  -- （无窗口、无索引）。随包副本放在数据目录里，Everything 见到同目录的
  -- Everything.ini 就自动进入便携模式，索引/配置本来就落在 exe 旁。
  local args = {}
  if query == "" then
    -- 没有关键词：不传 -search，只把 Everything 主窗口带到前台（空界面）。
    return args
  end
  if ctx.options.match_path == true then
    table.insert(args, "-matchpath")
  end
  if ctx.options.match_case == true then
    table.insert(args, "-case")
  end
  if ctx.options.whole_word == true then
    table.insert(args, "-wholeword")
  end
  if ctx.options.regex == true then
    table.insert(args, "-regex")
  end
  -- Everything 1.4 没有限制结果条数的命令行开关（-max-results 是 1.5 的），
  -- 传了会弹出「命令行选项」帮助窗口而不是执行搜索。
  table.insert(args, "-search")
  table.insert(args, query)
  return args
end

function run(_ctx)
  local source = ctx.options.source or "clipboard"
  local raw
  if source == "ocr" then
    raw = from_ocr()
  elseif source == "manual" then
    raw = from_manual()
  else
    raw = from_clipboard()
  end

  -- 没有文字也照常打开 Everything：空关键词只激活窗口，不把「剪贴板没字」当失败
  -- （否则用户看到的就是「点了没反应」）。
  local query = build_query(clean_lines(raw))

  -- 只启动一次：Everything 1.4 有单实例握手，若先起一个空实例再起搜索实例，
  -- 两个进程会互相转发并双双退出（实测 exit 0、无窗口）。
  local reused, resolved = program_state()
  if not reused and not resolved then
    fail("A416_PROGRAM_UNAVAILABLE", "error.program_missing", "hint.program_missing")
  end
  if not reused and ctx.options.launch_app == false then
    fail("A416_PROGRAM_UNAVAILABLE", "error.not_running", "hint.not_running")
  end
  local searched, err = pcall(ctx.process.run, "everything", build_args(query), { wait = false })
  if not searched then
    error({
      code = reused and "A500_ACTION_FAILED" or "A417_PROGRAM_LAUNCH_FAILED",
      message = reused and ctx.t("error.search_failed") or ctx.t("error.launch_failed"),
      hint = ctx.t("hint.program_missing"),
      detail = tostring(err),
    }, 0)
  end

  if query == "" then
    ctx.notify(ctx.t("done.opened"))
  else
    ctx.notify(ctx.t(reused and "done.reused" or "done.launched"))
  end
  return { ok = true, query = query, reused = reused }
end
