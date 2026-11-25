-- 动作设置页的「启动/检查 Everything」入口（manifest.setup）。
-- 只做两件事：确认随包程序可用（缺失说明安装异常），以及按选项预热实例。

local POLL_MS = 200
local LAUNCH_POLLS = 15

local function inspect()
  local ok, info = pcall(ctx.process.inspect, "everything")
  if not ok or type(info) ~= "table" then
    return nil
  end
  return info
end

function setup(_ctx)
  local info = inspect()
  -- JSON null 在 Lua 里是 light userdata 哨兵，只能用 type 判定「没有路径」。
  if info == nil or type(info.path) ~= "string" then
    return {
      ok = false,
      code = "A416_PROGRAM_UNAVAILABLE",
      message = ctx.t("error.program_missing"),
      hint = ctx.t("hint.program_missing"),
    }
  end
  if info.running then
    return { ok = true, running = true, path = info.path }
  end
  if ctx.options.launch_app == false then
    return { ok = true, running = false, path = info.path }
  end

  -- 同 main.lua：不传 -noapp-data（会让 Everything 1.4 立即退出）。
  local started, err = pcall(ctx.process.run, "everything", {}, { wait = false })
  if not started then
    return {
      ok = false,
      code = "A417_PROGRAM_LAUNCH_FAILED",
      message = ctx.t("error.launch_failed"),
      hint = ctx.t("hint.program_missing"),
      detail = tostring(err),
    }
  end
  for _ = 1, LAUNCH_POLLS do
    ctx.sleep(POLL_MS)
    local current = inspect()
    if current ~= nil and current.running then
      return { ok = true, running = true, path = current.path or info.path }
    end
  end
  return {
    ok = false,
    code = "A417_PROGRAM_LAUNCH_FAILED",
    message = ctx.t("error.launch_timeout"),
    hint = ctx.t("hint.program_missing"),
  }
end
