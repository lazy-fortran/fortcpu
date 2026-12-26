// The same as run.f90 with Verilator, to compare results and speed:
//     run IMAGE OUTPUT CYCLES [INPUT]
#include "Vfortcpu.h"
#include "Vfortcpu___024root.h"
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <vector>

static std::vector<char> bytes_of(const char *file) {
    std::ifstream f(file, std::ios::binary);
    return std::vector<char>(std::istreambuf_iterator<char>(f), {});
}

int main(int count, char **arguments) {
    if (count < 4) return 2;
    Vfortcpu s;
    s.clock = 0;
    s.reset = 0;
    s.eval();
    const std::vector<char> image = bytes_of(arguments[1]);
    for (size_t i = 0; i < image.size(); i++)
        reinterpret_cast<char *>(&s.rootp->fortcpu__DOT__ram[0])[0x200000 + i] = image[i];
    const std::vector<char> input = count > 4 ? bytes_of(arguments[4]) : std::vector<char>();
    FILE *output = fopen(arguments[2], "wb");
    const unsigned long cycles = strtoul(arguments[3], nullptr, 10);
    unsigned long n = 0;
    size_t next = 0;
    const auto start = std::chrono::steady_clock::now();
    while (n < cycles) {
        s.received = next < input.size();
        s.received_byte = next < input.size() ? input[next] : 0;
        s.clock = 0;
        s.eval();
        n++;
        const bool halted = s.halted;
        if (s.attention) {
            if (s.takes) next++;
            if (s.sends) { fputc(s.sent_byte, output); fflush(output); }
        }
        s.clock = 1;
        s.eval();
        if (halted) break;
    }
    const std::chrono::duration<double> time = std::chrono::steady_clock::now() - start;
    fprintf(stderr, "%lu cycles in %.2f s, %.2f MHz\n", n, time.count(), n / time.count() / 1e6);
    return s.halted ? 0 : 1;
}
