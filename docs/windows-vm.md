# Windows 虚拟机（QEMU，可选）

这是独立的 Windows 对照与测试环境，**不是 Steam Deck 的运行方式**。

| 路线 | 入口 | 使用的文件和设置 |
| --- | --- | --- |
| Steam Deck / Linux | [`deck/start-dnf.sh`](../deck/start-dnf.sh) | Proton/Wine；按 `current` 或 `DNF_HOME` 选版本；客户端设置在 `COMPAT` 前缀，服务端存档在 `state/<版本>/store/`。 |
| Windows 虚拟机 | [`vm/run.sh`](../vm/run.sh) | QEMU/KVM；Windows 磁盘 `vm/win10.qcow2`；`play` 挂载 `media/DNF70-v1.1.iso`。游戏及其设置在 Windows 内管理。 |

**两边互不调用。** QEMU 的显示、音频和网卡参数不影响 Deck；改 `current` 或升级 Proton 路线的游戏，不会替换 Windows 虚拟机里的游戏。仓库不附 Windows 磁盘、ISO 或游戏文件。

## 启动与回退选项

在支持 KVM 的 Linux 主机上，确认本地已有 Windows 磁盘和所需镜像，然后从仓库根目录执行：

```bash
bash vm/run.sh play
```

- **网络**：默认用户态 NAT，只提供出站连接，不配置入站转发。测试来源不明的程序或做离线对照时，用 `VM_NET=off bash vm/run.sh play`。
- **显示**：默认 `gtk-gl`（GTK 窗口 + 宿主侧 OpenGL）。本机实测解决了窗口放大时的音频颤动，不改变 Windows 的虚拟 VGA 设备。若宿主不支持或窗口黑屏，用 `VM_DISPLAY=gtk bash vm/run.sh play` 回退；`sdl` 可用于对照，但本机放大后遇到鼠标坐标异常。
- **音频**：PipeWire，默认请求 30 ms 输出延迟。`VM_AUDIO_LATENCY_MS=0` 恢复 QEMU 默认值。仅调音频参数没有消除本机全屏颤音，实际有效的变化是 GTK 的 OpenGL 显示方式。

启动参数只对新启动的虚拟机生效。修改前正常关闭 Windows，再重新运行脚本。
