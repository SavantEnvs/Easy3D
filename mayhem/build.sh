#!/usr/bin/env bash
# mayhem/build.sh — builds Easy3D's file loaders (util + core + fileio, bundled LASlib/LASzip/rply)
# twice: sanitized + DWARF-3 for the fuzz harnesses, and with normal flags for upstream's own
# unit tests (run by mayhem/test.sh). The top-level CMake project unconditionally pulls in the
# GUI/OpenGL/Vulkan stack (glfw, imgui, X11), which none of these modules use, so mayhem/Makefile
# compiles the three modules directly. Re-runnable (make is incremental) and fully offline.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS SRC

cd "$SRC"
B="$SRC/mayhem/build"

# build_lib <out dir> <flags> [make targets]: (re)build libeasy3d.a (and, with `algo`,
# libeasy3d_algo.a); a change of flags rebuilds every object.
build_lib() {
  local out="$1" flags="$2"; shift 2
  mkdir -p "$out"
  if [ "$(cat "$out/flags.txt" 2>/dev/null)" != "$CC $CXX $flags" ]; then
    printf '%s' "$CC $CXX $flags" > "$out/flags.txt"
  fi
  make -f "$SRC/mayhem/Makefile" -j"$MAYHEM_JOBS" SRC="$SRC" OUT="$out" FLAGS="$flags" CC="$CC" CXX="$CXX" "$@"
}

INC=(-I"$SRC" -I"$SRC/3rd_party/lastools/LASzip/src" -I"$SRC/3rd_party/lastools/LASlib/inc")

# 1) Sanitized library + harnesses.
FUZZ_FLAGS="-O1 $SANITIZER_FLAGS $DEBUG_FLAGS"
build_lib "$B/fuzz" "$FUZZ_FLAGS -fsanitize=fuzzer-no-link"
L="$B/fuzz"
$CXX $FUZZ_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$B/lsan_off.o"
$CC $FUZZ_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$B/standalone_main.o"

grep -v '^#' "$SRC/mayhem/targets.txt" | while read -r name kind ext extra; do
  [ -n "$name" ] || continue
  $CXX -std=c++17 $FUZZ_FLAGS -fsanitize=fuzzer-no-link "${INC[@]}" -I"$L/gen" -include "$L/gen/easy3d_defs.h" \
    -DFUZZ_KIND="$kind" -DFUZZ_EXT="\"$ext\"" $extra \
    -c "$SRC/mayhem/harnesses/fuzz_load.cc" -o "$B/$name.o"
  $CXX $FUZZ_FLAGS $LIB_FUZZING_ENGINE "$B/$name.o" "$B/lsan_off.o" "$L/libeasy3d.a" -lpthread -o "$SRC/$name"
  $CXX $FUZZ_FLAGS "$B/standalone_main.o" "$B/$name.o" "$B/lsan_off.o" "$L/libeasy3d.a" -lpthread -o "$SRC/$name-standalone"
done

# 2) Upstream's non-desktop unit tests (core, fileio, util, kdtree, algo, the CPU-only renderer and
#    mapple tests, viewer.apismoke and gui.meshpicker; the ctest entries in mayhem/unit_tests.txt),
#    built with normal flags (no sanitizers), so every entry upstream's Linux CI runs with `ctest -LE desktop` in the OpenGL
#    build is here except the algo_ext tests, which upstream registers only when CGAL is found
#    (easy3d_algo_ext). The desktop-labelled tests need a display and a GL context.
TEST_FLAGS="-O1 $COVERAGE_FLAGS"
build_lib "$B/test" "$TEST_FLAGS" all algo renderer viewer
T="$B/test"
mkdir -p "$B/tests"
# The extra sources upstream's tests/renderer, tests/mapple and tests/viewer CMakeLists compile in.
extra_srcs() {
  local m="$SRC/applications/Mapple/camera_path"
  case "$1" in
    renderer/camera_path_test|mapple/generated_path_test) echo "$m/camera_path.cpp" ;;
    renderer/camera_path_io_test) echo "$m/camera_path_io.cpp $m/camera_path.cpp" ;;
    renderer/keyframe_editor_test) echo "$m/keyframe_editor.cpp $m/keyframe_gizmo.cpp" ;;
    viewer/api_smoke/main) local a="$SRC/tests/viewer/api_smoke"
      echo "$a/interactive.cpp $a/offscreen.cpp $a/multi_view.cpp $a/custom_drawable.cpp $a/render_device.cpp" ;;
  esac
}
for t in $(cut -d' ' -f1 "$SRC/mayhem/unit_tests.txt" | sort -u); do
  exe="$B/tests/${t//\//_}"   # mayhem/test.sh runs the same name
  case "$t" in
    viewer/*|gui/*)
      $CXX -std=c++17 $TEST_FLAGS "${INC[@]}" -I"$T/gen" -include "$T/gen/easy3d_defs.h" -w \
        -I"$SRC/3rd_party/glew/include" -DEASY3D_BACKEND_OPENGL -DGLEW_NO_GLU \
        "$SRC/tests/$t.cpp" $(extra_srcs "$t") "$T/libeasy3d_viewer.a" "$T/libeasy3d_renderer.a" \
        "$T/libeasy3d_algo.a" "$T/libeasy3d.a" -lGL -ldl -lpthread -o "$exe" ;;
    renderer/*|mapple/*)
      $CXX -std=c++17 $TEST_FLAGS "${INC[@]}" -I"$T/gen" -include "$T/gen/easy3d_defs.h" -w \
        -I"$SRC/applications/Mapple" -I"$SRC/3rd_party/glew/include" -DEASY3D_BACKEND_OPENGL -DGLEW_NO_GLU \
        "$SRC/tests/$t.cpp" $(extra_srcs "$t") "$T/libeasy3d_renderer.a" "$T/libeasy3d_algo.a" "$T/libeasy3d.a" \
        -lGL -lpthread -o "$exe" ;;
    *)
      $CXX -std=c++17 $TEST_FLAGS "${INC[@]}" -I"$T/gen" -include "$T/gen/easy3d_defs.h" -w \
        "$SRC/tests/$t.cpp" "$T/libeasy3d_algo.a" "$T/libeasy3d.a" -lpthread -o "$exe" ;;
  esac
done
