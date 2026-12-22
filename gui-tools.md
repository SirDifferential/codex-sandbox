
## Qt desktop development

* Qt 6 Widgets, Qt Test, SVG, image plugins, qmake6, CMake, CTest, Ninja, clang-format, toml++ and GNU libunistring development headers are installed.
* Run `check-qt-toolchain` from a writable executable directory such as /work. It uses Qt offscreen by default. Runtime /tmp is mounted noexec.
* Use `with-headless-wayland check-qt-toolchain` or `with-headless-wayland ctest --test-dir BUILD_DIR --output-on-failure` for a private Weston compositor. For X11 use `QT_QPA_PLATFORM=xcb xvfb-run -a check-qt-toolchain`. Real desktop, IME and mixed-DPI acceptance still need a user session.
