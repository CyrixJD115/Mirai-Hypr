#pragma once
#include <GLES3/gl32.h>
#include <array>
#include <cstdint>
#include <string>

// The GPU half of the effect. Knows nothing about Hyprland: it warps one
// texture into one framebuffer and leaves the GL state as it found it.
namespace Vortex {
    struct SDraw {
        GLuint srcTexture = 0;
        GLuint dstFramebuffer = 0;
        int    dstW = 0, dstH = 0;
        // Pixel rects, in the same space. dst (0,0) sits at dstX,dstY.
        float dstX = 0, dstY = 0;
        float srcX = 0, srcY = 0, srcW = 1, srcH = 1; // the whole source texture
        float boxX = 0, boxY = 0, boxW = 1, boxH = 1; // the window
        float progress = 0;                           // 0 = whole window, 1 = swallowed
        float twist = 5, glow = 1;
        std::array<float, 3> accent = {0.F, 0.878F, 0.941F};
        bool  fringe = true;
        int   style = 0; // See open_style in main.cpp. 6 is resolved before drawing.
        float seed = 0;
    };

    struct SStats {
        uint64_t draws = 0, samples = 0, simplified = 0;
        double   lastUs = 0, avgUs = 0, maxUs = 0, recentUs = 0;
    };

    // All of these need a current GL context.
    bool          init(std::string& error);
    void          destroy();
    void          draw(const SDraw& d);
    const SStats& stats();
    void          resetStats();
}
