# Moni-Action-Everything

在 Moni 里一键用 [Everything](https://www.voidtools.com/) 搜索：剪贴板取词（或框选 OCR / 手输）→ 交给 Everything 出结果。

- 平台：Windows x64；适用于所有应用（`applies_to: []`）。
- 零安装步骤：动作包**内置** `everything.exe`，导入动作即完成安装。
- 复用已有、正在运行的 Everything，不会重复建索引。

## 工作方式

1. 取词：默认读取剪贴板（可在设置里改为框选 OCR 或手动输入）；
2. 清洗：去控制字符、合并多行（`and` 空格 / `or` 用 `|` / 只取第一行）；Everything 命令行只接受单个纯文本搜索串（内层引号会被拆成文件列表），因此不加短语引号；
3. 把参数交给 Everything：`-search <query>`，可选 `-matchpath`、`-case`、`-wholeword`、`-regex`（均为 Everything 1.4 的命令行开关）；
4. Everything 未运行且允许自动启动时，用随包副本直接启动（便携模式，索引/配置写在副本旁），约 200ms 轮询确认在线。

## 随包程序与索引位置

| 内容 | 位置 |
| --- | --- |
| 包内文件 | `actions/installed/<动作 ID>/<版本>/`（只读，受 `actions.lock` 校验） |
| 运行副本 | `actions/data/<动作 ID>/bundled/bin/everything.exe`（安装时由 Moni 复制） |
| 索引与配置 | `actions/data/<动作 ID>/bundled/bin/Everything.db`、`Everything.ini`（Everything 自建） |

- 安装时 Moni 会把 `programs[].bundled` 声明的可执行文件复制到动作数据目录，并把同目录的语言包一并复制；
- 升级动作会更新运行副本，**数据目录整体保留**；如 Everything 判定索引版本不兼容会自行重建（可接受）；
- 卸载动作会删除 `actions/data/<动作 ID>/`，索引随之清理；
- 不写注册表、不请求管理员权限，也不改动你已安装的 Everything 配置。

## 设置项

| 选项 | 默认 | 说明 |
| --- | --- | --- |
| 取词来源 | 剪贴板 | 剪贴板 / 框选 OCR / 手动输入 |
| 未运行时自动启动 | 开 | 关闭后未运行会直接提示 |
| 多行处理 | and | `and` / `or` / `first` |
| 匹配完整路径 / 区分大小写 / 全字匹配 / 正则 | 关 | 对应 Everything 命令行开关（1.4 无结果条数开关） |

## 权限

`process.spawn:everything`、`clipboard.read`、`screen.capture`、`ocr.run`、`ui.form`、`notify`。

## 错误码

| 码 | 含义 |
| --- | --- |
| `A101_NO_TEXT` | 没有可搜索的文字 |
| `A416_PROGRAM_UNAVAILABLE` | Everything 未运行且未允许自动启动，或副本不可用 |
| `A417_PROGRAM_LAUNCH_FAILED` | 启动失败 / 超时 |
| `A500_ACTION_FAILED` | 剪贴板、框选、OCR 或调用失败 |
| `A502_CANCELLED` | 用户取消框选或表单 |

## 打包与上架

```bash
python tools/pack.py                      # 产出 <id>-<version>.zip（在仓库上一级目录）
node tools/moni_sign.mjs sign <zip>       # 可选：Ed25519 签名边车 .sig
moni-actions-devtools check .             # 本地校验清单 / 入口 / 随包程序
node --test tests/*.test.mjs              # 清单与语言包一致性
```

含随包可执行文件的动作包在上架市场时必须同时上传 `.sig`。

## 第三方组件

| 组件 | 版本 | 来源 | 许可 |
| --- | --- | --- | --- |
| Everything | 1.4.1.1032 (x64) | <https://www.voidtools.com/downloads/> | 免费软件，允许随包再分发（见 voidtools 许可条款） |
| Everything.lng | 同版本 | 官方语言包 | 随 Everything 分发 |

## 许可

MIT（动作自身代码）；Everything 版权归 voidtools 所有。
