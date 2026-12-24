<p align="center"><img src="docs/hero.jpg" alt="仓鼠监控：Mac 菜单栏里的仓鼠和半透明的服务器监控窗口" width="100%"></p>

<p align="center">
  <b>住在 Mac 菜单栏里的小仓鼠，替你看着服务器。</b><br>
  点一下，弹出半透明窗口：CPU、内存、硬盘、网速、Docker 容器、最占内存的进程。
</p>

<p align="center">
  <a href="../../releases/latest"><b>下载</b></a> &nbsp;&nbsp; <a href="#第一次使用">第一次使用</a> &nbsp;&nbsp; <a href="#自己编译">自己编译</a> &nbsp;&nbsp; <a href="#english">English</a>
</p>

## 看它就知道服务器怎么样

<table>
  <tr>
    <td width="33%"><img src="docs/state-run.webp" alt="仓鼠在滚轮里跑"></td>
    <td width="33%"><img src="docs/state-sleep.webp" alt="仓鼠趴着睡觉"></td>
    <td width="33%"><img src="docs/state-sweat.webp" alt="仓鼠在冒汗"></td>
  </tr>
  <tr>
    <td><b>在跑</b><br>CPU 越忙，跑得越快</td>
    <td><b>睡着了</b><br>CPU 低于 6%，没什么事</td>
    <td><b>冒汗</b><br>内存用了 85% 以上</td>
  </tr>
</table>

嫌它跑来跑去太吵，点“让它睡觉”，它就一直睡，菜单栏图标完全不动，数字照常更新。

## 滚轮有三种颜色

<p align="center">
  <img src="docs/run-white.webp" width="30%" alt="白色滚轮"> <img src="docs/run-sky.webp" width="30%" alt="天蓝色滚轮"> <img src="docs/run-mint.webp" width="30%" alt="薄荷绿滚轮">
</p>

## 它做什么，不做什么

- **服务器上不用装东西。** 用你现有的 SSH 登录，只运行读取命令，不改任何内容。命令全在 [`Server.swift`](Sources/Server.swift) 里，可以自己看。
- **不收集数据。** 只连你填的那台服务器，没有统计，也不联网检查更新。
- **很省。** 在 MacBook Air 上实测：平时 CPU 0.2%、内存 21 MB；窗口打开时 CPU 0.7%、内存 44 MB。
- 跟随系统的深色和浅色模式，可以设成开机自动打开。
- 目前一次看一台服务器，界面只有中文，不发通知。

## 第一次使用

需要：Apple 芯片的 Mac，macOS 14 或更新；一台能用 SSH 密钥免密码登录的 Linux 服务器。

1. 到 [Releases](../../releases/latest) 下载 zip，解压后把“仓鼠监控”拖进“应用程序”。
2. 打开它。应用没有经过苹果公证，第一次会被拦下：到“系统设置 → 隐私与安全性”，往下找到它，点“仍要打开”。
3. 点菜单栏的仓鼠 → 设置，填上服务器在 `~/.ssh/config` 里的名字，保存。

菜单栏太挤时（尤其是有刘海的 Mac），系统可能把仓鼠图标藏起来。这时再双击一次应用，窗口会直接从屏幕右上角弹出。

先在终端里试一下，不问密码就能登录才行：

```bash
ssh my-server
```

## 给服务起个好认的名字

不设置也能用：容器按 Docker Compose 项目自动合并成一行。想改名字、加上 systemd 服务，或者标明哪些停着是正常的，就新建 `~/.config/hamster-monitor/config.json`：

```json
{
  "names":  [{ "prefix": "nginx", "name": "网站" }, { "prefix": "postgres", "name": "数据库" }],
  "units":  [{ "prefix": "my-backup", "name": "备份" }],
  "paused": ["备份"]
}
```

| 字段 | 作用 |
|---|---|
| `names` | 容器名以 `prefix` 开头的合并成一行，显示成 `name` |
| `units` | 另外要看的 systemd 用户服务 |
| `paused` | 这些停着时显示“已暂停”，不报警 |

保存后下次刷新就生效。

## 自己编译

装好 Xcode 命令行工具，然后：

```bash
git clone https://github.com/lin-pycom/hamster-monitor.git && cd hamster-monitor && ./build.sh
```

应用会出现在 `build/` 里。没有第三方依赖。

想先看看样子，不连服务器：

```bash
open build/仓鼠监控.app --args --open -demo fake
```

仓鼠是用 Blender 建的模型，全部由脚本生成，在 [`blender/hamster.py`](blender/hamster.py)，怎么渲染写在文件开头。

## 更新记录

看 [CHANGELOG.md](CHANGELOG.md)。

## English

A 3D hamster in your Mac menu bar that watches a Linux server over SSH. It runs faster when the CPU is busy, sleeps when idle, and sweats when memory runs low. Click it for a translucent panel with CPU, memory, disk, network, Docker containers and top processes.

Nothing to install on the server: it only runs read commands through your existing SSH login. Requires an Apple silicon Mac with macOS 14 or later. The interface is in Chinese for now.

## 许可

[MIT](LICENSE)
