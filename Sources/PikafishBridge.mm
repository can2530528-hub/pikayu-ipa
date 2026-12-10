//
//  PikafishBridge.mm
//  把 Pikafish 引擎塞进 App 进程内，用 pipe 模拟桌面版的 stdin/stdout
//

#import "PikafishBridge.h"

#include <unistd.h>
#include <cstring>
#include <iostream>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

#include "uci.h"
#include "tune.h"
#include "misc.h"

using namespace Stockfish;

namespace {

int  g_in[2]  = {-1, -1};   // 我们写 g_in[1] ，引擎从 g_in[0] 读
int  g_out[2] = {-1, -1};   // 引擎写 g_out[1]，我们从 g_out[0] 读
std::thread g_thread;
bool g_started = false;
std::once_flag g_once;

// 读侧的行缓冲，只有 pk_read_line 的调用线程会碰它
std::string g_linebuf;
std::mutex  g_write_mutex;

void engine_main() {
    // argc=0 / argv=nullptr 是安全的：CommandLine 只在 argc>0 时取 argv[0]
    auto cli = CommandLine(0, nullptr);
    auto uci = std::make_unique<UCIEngine>(std::move(cli));
    Tune::init(uci->engine_options());
    uci->loop();          // 阻塞：从 stdin 读命令，向 stdout 打结果
}

}  // namespace

extern "C" {

int pk_start(void) {
    if (g_started) return 0;

    if (pipe(g_in) != 0) return -1;
    if (pipe(g_out) != 0) return -2;

    // 引擎侧：stdin 接 g_in[0]，stdout 接 g_out[1]
    if (dup2(g_in[0], STDIN_FILENO) < 0) return -3;
    if (dup2(g_out[1], STDOUT_FILENO) < 0) return -4;

    // 管道不是 tty，iostream 默认全缓冲，会导致 info 行迟迟出不来
    std::cout.setf(std::ios::unitbuf);
    std::cout.flush();

    g_started = true;
    g_thread  = std::thread(engine_main);
    return 0;
}

void pk_send(const char *line) {
    if (!g_started || !line) return;
    std::lock_guard<std::mutex> lock(g_write_mutex);
    std::string s(line);
    s.push_back('\n');
    size_t off = 0;
    while (off < s.size()) {
        ssize_t n = write(g_in[1], s.data() + off, s.size() - off);
        if (n <= 0) return;
        off += static_cast<size_t>(n);
    }
}

int pk_read_line(char *out, int cap) {
    if (!g_started || !out || cap <= 1) return -1;

    for (;;) {
        size_t pos = g_linebuf.find('\n');
        if (pos != std::string::npos) {
            std::string line = g_linebuf.substr(0, pos);
            g_linebuf.erase(0, pos + 1);
            if (!line.empty() && line.back() == '\r') line.pop_back();
            if (line.empty()) continue;                       // 跳过空行
            int n = static_cast<int>(std::min<size_t>(line.size(), static_cast<size_t>(cap - 1)));
            std::memcpy(out, line.data(), static_cast<size_t>(n));
            out[n] = '\0';
            return n;
        }

        char tmp[4096];
        ssize_t r = read(g_out[0], tmp, sizeof(tmp));
        if (r <= 0) return -1;                                 // EOF / 出错
        g_linebuf.append(tmp, static_cast<size_t>(r));
    }
}

void pk_stop(void) {
    if (!g_started) return;
    pk_send("quit");
    g_started = false;
    if (g_thread.joinable()) g_thread.detach();
    if (g_in[0]  >= 0) { close(g_in[0]);  g_in[0]  = -1; }
    if (g_in[1]  >= 0) { close(g_in[1]);  g_in[1]  = -1; }
    if (g_out[0] >= 0) { close(g_out[0]); g_out[0] = -1; }
    if (g_out[1] >= 0) { close(g_out[1]); g_out[1] = -1; }
}

}  // extern "C"
