# GitHub 发布说明

项目建议名称：`cc-usage-widget`。

建议仓库描述：Windows 桌面用量浮窗，读取 CC Switch 余额，统计 Codex 任务费用，支持多任务队列、倍率学习及深浅主题。

## 本次整理

应用统一放入 `src/widget/`；测试、构建脚本、配置示例和文档分别独立。历史备份、第三方源码、个人快照和旧压缩包保留在本机并由 `.gitignore` 排除。默认手动倍率已清空，原本机配置备份留在忽略的 `work/` 中。当前安装版未被覆盖。

新增 README、使用说明、开发说明、问题模板、Windows CI 和白名单发布脚本。`0.1.0` 为本次准备的首个版本号。

## 发布前

1. 确认作者署名、仓库名和许可证；检查图标等素材的使用权。本次未代替作者选择许可证。
2. 运行 `npm test`、`npm run test:startup`、`npm run build`。
3. 查看暂存清单，确认没有个人数据和第三方工作副本；不要直接提交旧压缩包或整个工作目录的备份。
4. 在 GitHub 创建空仓库，首次推送后检查 Actions。此工作目录尚未自动连接远程或推送。
5. 创建 `v0.1.0` Release，附加 `dist/cc-usage-widget-v0.1.0-windows.zip`。

首次提交可使用以下命令，远程地址替换为自己的仓库：

```powershell
git init
git add .gitignore .gitattributes README.md package.json src tests scripts docs examples .github
git diff --cached --stat
git diff --cached
git commit -m "Prepare initial public release"
git branch -M main
git remote add origin https://github.com/YOUR-NAME/cc-usage-widget.git
git push -u origin main
```

## Release 文案

CC Usage Widget v0.1.0：面向 Windows 的 CC Switch 余额与 Codex 任务费用浮窗。

- 四种深浅主题，紧凑界面和自动保存设置。
- 组别切换、倍率显示、自动学习与任务结束余额刷新。
- 多任务计费队列、完成倒计时、排队徽章和历史模型信息。
- 云朵状态提示与依次跳动的省略号。
- 自动刷新 3–60 秒，默认 3 秒。

需要 Windows PowerShell/WPF、Node.js 22.13+ 和已配置的 CC Switch。费用为本机已上报用量的估算，以渠道账单为准。解压后双击 `启动.vbs`；升级前备份个人配置。
