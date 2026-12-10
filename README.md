# 象棋 AI（iPhone 原生壳 + Pikafish 引擎）

自用的 iPhone 象棋 App：界面是 SwiftUI 写的，引擎是 **Pikafish 2026-09-06** 的 C++ 源码，
以「静态编译进 App + 进程内管道」的方式运行。**不需要越狱，不需要 Mac，
用 GitHub Actions 的 macOS runner 出 unsigned IPA，再用你自己的签名工具（全能签）安装。**

## 为什么不是「启动引擎进程」

iOS 禁止 `fork`/`exec`，桌面版那种「起一个 pikafish.exe 然后喂 UCI」的做法在手机上不可能。
所以 `Sources/PikafishBridge.mm` 做了等价的事：

1. 建两根 pipe，`dup2` 到当前进程的 `STDIN_FILENO` / `STDOUT_FILENO`；
2. 后台线程里构造 `UCIEngine` 并调用 `uci->loop()`（引擎以为自己在跟控制台说话）；
3. Swift 侧用 `pk_send` / `pk_read_line` 收发 UCI 文本，和桌面版完全同一套协议。

## 目录

```
Sources/
  App.swift              入口
  ContentView.swift      界面（状态栏 / 棋盘 / 读数 / 按钮 / 设置 / 着法）
  BoardView.swift        Canvas 画棋盘，尺寸自适应，点选走子
  GameModel.swift        对局状态机 + 引擎调度
  EngineClient.swift     UCI 解析（depth / score / nps / pv / bestmove）
  Rules.swift            完整规则：马腿、炮架、过河兵、九宫、飞将、自将检测
  PikafishBridge.h/.mm   引擎进程序桥（pipe + dup2）
Engine/                  Pikafish C++ 源码（不含 main.cpp）
Resources/pikafish.nnue  神经网络权重 48MB
project.yml              XcodeGen 工程描述
.github/workflows/build-ipa.yml   云端出包
```

## 出包步骤（全程在 Windows 上操作）

1. 在 GitHub 建一个空仓库（Private 也可以）。
2. 把这个目录推上去：

```bash
cd XiangqiApp
git init
git add .
git commit -m "xiangqi ios app"
git branch -M main
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git push -u origin main
```

3. 打开仓库的 **Actions** 页，等 `build-ipa` 跑完（首次约 10～15 分钟，主要耗在编译引擎）。
4. 在运行记录页底部下载 artifact **`Xiangqi-unsigned-ipa`**，解压得到 `Xiangqi-unsigned.ipa`。
5. 把这个 IPA 丢进全能签 → 用自己的证书签 → 装机。
   - iOS 17+ 首次启动要去「设置 → 隐私与安全性 → 开发者模式」打开并重启；
   - 再回「设置 → 通用 → VPN与设备管理」信任你的证书。

如果第 3 步失败，把 artifact 里的 **`build-log`** 下载下来发我，那里面是完整的 `xcodebuild` 报错。

## 界面与用法

- 点自己的棋子 → 出现可走点 → 点目标格落子；引擎自动应招。
- 顶部：当前行棋方、引擎名/状态、红方视角评分（`+1.20` 这种）。
- 中段：深度 / 每秒节点 / 耗时，以及引擎主变。
- 按钮：新局、悔棋（人机模式退两步）、提示（绿箭头，不落子）、翻转。
- 设置：模式（我执红 / 我执黑 / 双人 / 纯分析）、思考档（时间或限深）、线程、哈希。
- **巅峰分析**：4 线程 / 256MB / 10 秒 / 纯分析（手机散热上限，见下）。
- **练棋档**：1 线程 / 64MB / 深度 4，约业余强手，能下得动。

## 手机上要注意的两件事

1. **别把线程开到 8**。手机是大小核 + 被动散热，跑满核两三秒就掉频，
   净吞吐反而下降（跟桌面 i9 上测出的规律一样，只是更早发生）。
   2～4 线程是甜点区。
2. **哈希别超过 256MB**。iOS 对单进程内存有限制，权重本身已占 ~50MB，
   哈希开太大会被系统杀掉，表现为「引擎启动失败」。界面会显示错误行。

## 强度

iPhone 上 4 线程 / 1 秒大概是 depth 14～16。按引擎天梯刻度这已经在 3500 以上，
仍是「远超特级大师」的量级——手机算力的短板不影响这个结论。

## 许可

引擎来自 Pikafish（GPL-3.0），源码随仓库一起提供。自己用无所谓；
如果要分发这个 App，整体需要按 GPL-3.0 开源。
