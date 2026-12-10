//
//  PikafishBridge.h
//  iPhone 内运行 Pikafish 的最小 C 桥
//
//  iOS 不允许 fork/exec 外部进程，所以这里把引擎当库编进 App：
//  用两个 pipe 接管进程的 stdin/stdout，再在后台线程里跑 UCIEngine::loop()，
//  等于把桌面版的 "启动 pikafish.exe + 管道通信" 原样搬到进程内部。
//

#ifndef PIKAFISH_BRIDGE_H
#define PIKAFISH_BRIDGE_H

#ifdef __cplusplus
extern "C" {
#endif

/// 启动引擎（幂等）。返回 0 成功，负数为错误码。
int  pk_start(void);

/// 发送一行 UCI 命令（自动补 \n）。
void pk_send(const char *line);

/// 阻塞读一行引擎输出。返回长度，出错/EOF 返回 -1。
/// 只允许单一读线程调用。
int  pk_read_line(char *out, int cap);

/// 让引擎退出（"quit"），并关闭管道。
void pk_stop(void);

#ifdef __cplusplus
}
#endif

#endif /* PIKAFISH_BRIDGE_H */
