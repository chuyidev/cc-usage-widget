# CC Usage Widget · CC 用量浮窗

面向 Windows 的轻量桌面浮窗，读取 CC Switch 渠道余额，并按 Codex 本机会话中的用量事件估算任务费用。使用 PowerShell/WPF 和 Node.js，无需安装 npm 依赖。

本项目为独立工具，与 OpenAI、Anthropic 及 CC Switch 官方无隶属关系。Codex / Claude Code 主题名称仅用于描述视觉风格。

## 界面预览

以下图片由应用实际 WPF 界面渲染，使用脱敏演示数据，不代表真实账户或账单。

| Codex · 白天 | Codex · 黑夜 |
| --- | --- |
| ![Codex 白天主题](docs/images/codex-light.png) | ![Codex 黑夜主题](docs/images/codex-dark.png) |

| Claude Code · 白天 | Claude Code · 黑夜 |
| --- | --- |
| ![Claude Code 白天主题](docs/images/claude-light.png) | ![Claude Code 黑夜主题](docs/images/claude-dark.png) |

多任务费用队列与排队徽章：

![多任务队列及排队数量](docs/images/task-queue.png)

云朵状态气泡（静态预览不展示跳点动画）：

![云朵统计状态提示](docs/images/cloud-status.png)

设置页面：

![浮窗设置页面](docs/images/settings.png)

## 功能

- 在浮窗切换显示组别，查看余额与倍率；不会切换 CC Switch 的实际渠道。
- Codex、Claude Code 两套配色，各有浅色和深色模式。
- 按任务独立统计费用，支持并发队列、排队徽章、完成边框、倒计时和手动关闭。
- 云朵气泡提示统计、倍率计算与结算状态，省略号依次跳动。
- 任务结束后刷新余额；可另开定时刷新，间隔 3–60 秒，默认 3 秒。
- 历史显示组别、模型、请求数、估算费用及任务后余额。
- 设置自动保存：大小 70%–140%、背景透明度 0–100%、费用小数 0–8 位、显示任务数 1–6、完成停留 1–120 秒。默认显示 3 个任务，停留 15 秒。

## 环境要求

- Windows，具备 Windows PowerShell 5.1 与 WPF。
- Node.js 22.13 或以上，支持 `node:sqlite`。建议安装到 PATH；程序也会尝试寻找 Codex 桌面运行时中的 Node.js。
- 已安装并配置 CC Switch，数据库位于 `%USERPROFILE%\.cc-switch\cc-switch.db`。
- 渠道已启用兼容的 `request + extractor` 用量查询脚本。
- 任务统计依赖本机 Codex 的自定义渠道会话日志。余额查询和 Claude Code 视觉主题不代表支持 Claude Code 的任务日志统计。

CC Switch 的数据库结构与 Codex 日志格式可能随版本变化，目前没有完整版本兼容矩阵。

## 开始使用

下载发布包并完整解压到一个可写目录，双击 `启动.vbs`。源码运行则双击 `src/widget/启动.vbs`。请保留同目录的全部文件。

点击组名切换浮窗显示的渠道；点击余额或刷新图标更新余额。通过右上角菜单或右键打开设置、历史、托盘或退出。拖动余额区域移动浮窗。设置修改后立即保存，透明度 100% 表示背景完全透明。

收起后可双击托盘图标恢复。需要开机仅驻留托盘时，可自行在 Windows 启动目录中创建指向 `启动.vbs --tray` 的快捷方式；程序不会自动安装开机启动项。

## 费用与倍率

金额按 CC Switch `model_pricing` 中的模型单价、上报 Token 和倍率估算，拆分未缓存输入、缓存读取、缓存写入与输出。倍率优先级为：本地手动配置 → 渠道显式倍率 → 自动学习值。没有确定倍率时显示待测，并在任务运行时提示计算中。

设置中的“组别手动倍率”可直接输入例如 `0.5`，离开输入框或关闭设置时自动保存，对当前组所有模型生效。留空可清除组别覆盖，恢复模型配置或自动倍率。浮窗立即更新倍率，新任务使用新倍率，进行中的任务与历史费用保持原计费配置。

也可参考 [倍率示例](examples/cost-rates.example.json)，编辑 `src/widget/cost-rates.json`（发布包中为同目录文件），使用真实渠道 ID 和模型名。`*` 表示该组所有模型的手动覆盖，优先于单模型配置；仓库默认配置为空。

自动学习需要可比较的任务前后余额、稳定扣费等条件；并发或余额不可比时会跳过校准。费用仅覆盖本机已上报用量，可能受日志延迟、缺失价格、倍率变化、其他设备消费及额外收费影响，最终以服务商账单为准。历史的任务后余额是结算时查询到的账户余额，不是并发任务各自独占的扣费凭证。

## 数据与隐私

程序只读 CC Switch 数据库，但会读取其中的凭据并向配置的用量查询地址发起网络请求，不另存 API Key。只使用自己信任的查询脚本；Node.js `vm` 不是安全隔离边界。

| 数据 | 位置 |
| --- | --- |
| 界面偏好 | 程序目录 `preferences.json` |
| 手动倍率 | 程序目录 `cost-rates.json` |
| 学习倍率 | 程序目录 `learned-rates.json` |
| 最近 100 条任务历史 | `%USERPROFILE%\.cc-switch\cc-usage-task-history.json` |
| Codex 日志来源 | `%CODEX_HOME%\sessions`，未设置时为 `%USERPROFILE%\.codex\sessions` |

不要上传数据库、会话日志、个人倍率、偏好或历史文件。升级时先退出程序，再覆盖发布文件；保留本地偏好和学习倍率，手动倍率文件请单独备份后恢复。

## 开发与构建

```powershell
npm test
npm run test:startup
npm run build
```

不需要执行 `npm install`。启动测试在 Windows 创建隔离的模拟环境，不使用真实渠道凭据；构建输出到 `dist/`，使用文件白名单且强制清空发布包中的手动倍率。CI 执行相同检查。

```text
src/widget/   可直接运行的应用、WPF 界面与默认配置
tests/        计费、倍率学习与模拟启动测试
scripts/      发布包构建
examples/     脱敏配置示例
docs/         使用、开发和 GitHub 发布说明
.github/      CI 与问题反馈模板
```

更多内容见 [使用说明](docs/USAGE.md)、[开发说明](docs/DEVELOPMENT.md) 和 [GitHub 发布说明](docs/GITHUB_RELEASE.md)。本地 `work/` 为历史实验区，不属于项目源码，也不会进入发布包。

## 授权状态

当前尚未指定开源许可证。公开仓库不等于授予再分发或修改许可；首次公开前应由项目所有者确定许可证及第三方素材的使用权。
