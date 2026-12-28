// Exercise the actual GLES shader on synthetic, partly transparent content.
// c++ -std=c++20 tests/vortex.cpp plugins/vortex/vortex_gl.cpp -lEGL -lGLESv2 -o build/test-vortex
// FURARCHY_VORTEX_DUMP=/existing/directory build/test-vortex
#include "../plugins/vortex/vortex_gl.hpp"
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <vector>

static void check(bool ok, const char* why) {
    if (ok) return;
    std::fprintf(stderr, "%s\n", why);
    std::exit(1);
}

int main() {
    EGLDisplay display = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, nullptr);
    check(eglInitialize(display, nullptr, nullptr), "Cannot open surfaceless EGL");
    EGLint attrs[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
    EGLContext ctx = eglCreateContext(display, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, attrs);
    check(ctx && eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, ctx), "Cannot start GLES 3");
    std::string error;
    if (!Vortex::init(error)) check(false, error.c_str());

    constexpr int w = 384, h = 240;
    using Pixel = std::array<uint8_t, 4>;
    std::vector<Pixel> src(w * h), out(w * h);
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            const bool line = x % 32 < 2 || y % 20 < 2;
            src[y * w + x] = line ? Pixel{160, 90, 50, 255} : Pixel{20, 24, 34, 188};
        }
    }
    GLuint textures[2], fb;
    glGenTextures(2, textures);
    for (GLuint tex : textures) {
        glBindTexture(GL_TEXTURE_2D, tex);
        glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, w, h);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    }
    glGenFramebuffers(1, &fb);
    glBindFramebuffer(GL_FRAMEBUFFER, fb);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, textures[1], 0);
    check(glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE, "Incomplete output framebuffer");
    glBindTexture(GL_TEXTURE_2D, textures[0]);
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, src.data());

    Vortex::SDraw d{.srcTexture = textures[0], .dstFramebuffer = fb, .dstW = w, .dstH = h,
                     .dstX = 75, .dstY = 23, .srcX = 75, .srcY = 23, .srcW = w, .srcH = h,
                     .boxX = 75, .boxY = 23, .boxW = w, .boxH = h, .seed = 0.48F};
    for (bool full : {true, false}) {
        d.fringe = full;
        for (d.style = 7; d.style <= 13; ++d.style) {
            std::printf("style %d (%s)\n", d.style, full ? "full" : "light");
            for (float p : {1.F, .99F, .8F, .65F, .5F, .35F, .2F, .01F, 0.F}) {
                d.progress = p;
                Vortex::draw(d);
                glReadPixels(0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, out.data());
                check(glGetError() == GL_NO_ERROR, "Drawing failed");
                int nonzero = 0, same = 0;
                for (size_t i = 0; i < out.size(); ++i) {
                    auto [r, g, b, a] = out[i];
                    check(std::max({r, g, b}) <= a, "Invalid premultiplied colour");
                    nonzero += a != 0;
                    same += out[i] == src[i];
                }
                if (p == 1.F) check(nonzero == 0, "Visible before reveal");
                if (p == .99F) check(same == 0, "Content flashed before reveal");
                if (p == .5F) check(nonzero > 0 && same < w * h, "Missing effect");
                if (p == 0.F) check(out == src, "Window didn't settle");
            }
        }
    }
    Vortex::destroy();
    eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    eglDestroyContext(display, ctx);
    eglTerminate(display);
}
