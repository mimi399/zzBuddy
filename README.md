# zzBuddy

zzBuddy 是一只用 Godot 4.6.1 制作的 Windows 桌宠。小布会按排班耕地，午休时收锄，夜间蜷起来睡觉。你可以更换皮肤、查看工作计时，也可以把它收进任务栏右侧的通知区域。

## 运行桌宠

安装 Godot 4.6.1，在仓库根目录运行以下命令。也可以用 Godot 编辑器打开 `desktop/project.godot` 后运行主场景。

```powershell
godot --path desktop
```

点小布打开面板，在“工作”中设置排班。右键小布选择“开始耕地”，切到其他页面后也会继续按作息工作。单击托盘图标可恢复桌宠。

## 项目目录

| 目录 | 内容 |
| --- | --- |
| [desktop](desktop) | Godot 桌宠、皮肤、工作卡片和 Windows 托盘扩展 |
| [server](server) | Go 后端、PostgreSQL、Redis 和部署配置 |
| [server/web](server/web) | Next.js Web 客户端 |

[开发指南](DEVELOPMENT.md)包含桌面调试、动作测试和 Windows 打包方法，也可阅读 [PDF 版](output/pdf/zzBuddy-development.pdf)。部署服务端和 Web 客户端请参阅[后端启动说明](server/README.md)及[前端启动说明](server/web/README.md)。版本变化见[更新日志](CHANGELOG.md)。

单台 Linux 主机的 HTTPS 部署见[线上部署说明](server/deploy/README.md)。

## 许可证

本项目采用 [MIT 许可证](LICENSE)。
