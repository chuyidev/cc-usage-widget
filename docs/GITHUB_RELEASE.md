# GitHub 发布说明

仓库地址是 https://github.com/chuyidev/cc-usage-widget

## 发布流程

```powershell
npm test
npm run test:startup
npm run build
gh release create v0.1.0 dist/cc-usage-widget-v0.1.0-windows.zip --title "CC Usage Widget v0.1.0" --notes-file docs/RELEASE_NOTES.md
```

仓库使用 MIT License。构建脚本只复制运行所需文件，并清空发布包中的手动倍率配置。个人偏好、学习倍率、任务历史、数据库和会话日志不会进入发布包。
