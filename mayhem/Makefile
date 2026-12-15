# mayhem/Makefile — builds Easy3D's util + core + fileio + kdtree modules (plus algo, renderer, viewer and gui for the tests) (and the bundled LASlib/LASzip and
# rply they need) as one static library, without the GUI/OpenGL/Vulkan stack the top-level CMake
# project requires. Invoked by mayhem/build.sh:  make -f mayhem/Makefile OUT=<dir> FLAGS="<cflags>"
# Sources come from the upstream tree (lastools from its own CMakeLists list), so new upstream
# files in these modules are picked up automatically.
SRC   ?= /mayhem
OUT   ?= $(SRC)/mayhem/build/lib
FLAGS ?= -O1
CC    ?= clang
CXX   ?= clang++

LAS_SRCS  := $(addprefix 3rd_party/lastools/,$(shell grep -o 'LAS[A-Za-z]*/src/[A-Za-z0-9_]*\.cpp' $(SRC)/3rd_party/lastools/CMakeLists.txt))
E3D_SRCS  := $(patsubst $(SRC)/%,%,$(wildcard $(SRC)/easy3d/util/*.cpp $(SRC)/easy3d/core/*.cpp $(SRC)/easy3d/fileio/*.cpp))
# easy3d/kdtree and its bundled ANN / ETH kd-tree (FLANN and nanoflann are header-only): needed only
# by upstream's kdtree_test; the fuzz harnesses don't reference them, so they are not linked in there.
KD_SRCS   := $(patsubst $(SRC)/%,%,$(wildcard $(SRC)/easy3d/kdtree/*.cpp $(SRC)/3rd_party/kdtree/ANN/*.cpp $(SRC)/3rd_party/kdtree/ETH_Kd_Tree/*.cpp))
CXX_SRCS  := $(E3D_SRCS) $(KD_SRCS) $(LAS_SRCS)
C_SRCS    := 3rd_party/rply/rply.c
OBJS      := $(addprefix $(OUT)/obj/,$(CXX_SRCS:.cpp=.o) $(C_SRCS:.c=.o))

INCLUDES  := -I$(SRC) -I$(SRC)/3rd_party/lastools/LASzip/src -I$(SRC)/3rd_party/lastools/LASlib/inc -I$(OUT)/gen
DEFINES   := -include $(OUT)/gen/easy3d_defs.h -include cstring

# easy3d/algo and the solvers it bundles, as a second archive built only for upstream's algo/ tests
# (`make ... algo`); each 3rd_party module's sources come from its own CMakeLists list (commented-out
# lines skipped).
ALGO_3RD  := poisson ransac triangle tetgen glutess opcode polypartition
listed     = $(addprefix 3rd_party/$(1)/,$(shell sed '/^[[:space:]]*\#/d' $(SRC)/3rd_party/$(1)/CMakeLists.txt | grep -oE '[A-Za-z0-9_/]+\.(cpp|cxx|c)\b'))
ALGO_SRCS := $(patsubst $(SRC)/%,%,$(wildcard $(SRC)/easy3d/algo/*.cpp)) $(foreach m,$(ALGO_3RD),$(call listed,$(m)))
ALGO_OBJS := $(addprefix $(OUT)/obj/,$(addsuffix .o,$(basename $(ALGO_SRCS))))

# easy3d/renderer with its OpenGL backend (bundled GLEW is compiled in through backends/opengl), as a
# third archive built only for upstream's CPU-only renderer/mapple tests (`make ... renderer`); the
# definitions are the ones easy3d/renderer/CMakeLists.txt sets for the OpenGL build.
REND_SRCS := $(patsubst $(SRC)/%,%,$(wildcard $(SRC)/easy3d/renderer/*.cpp $(SRC)/easy3d/renderer/backends/clipping.cpp \
               $(SRC)/easy3d/renderer/backends/opengl/*.cpp))
REND_OBJS := $(addprefix $(OUT)/obj/,$(REND_SRCS:.cpp=.o))

all: $(OUT)/libeasy3d.a
algo: $(OUT)/libeasy3d_algo.a
renderer: $(OUT)/libeasy3d_renderer.a
viewer: $(OUT)/libeasy3d_viewer.a

# easy3d/viewer + easy3d/gui and the bundled GLFW (X11 backend, the C sources
# 3rd_party/glfw/src/CMakeLists.txt lists for Linux) as a fourth archive, built only for upstream's
# viewer.apismoke and gui.meshpicker tests (`make ... viewer`). GLFW dlopens libX11 at run time, so only
# the X11 headers are needed to build it. The viewer's file dialogs are easy3d_util's Linux
# implementation without GTK (zenity/kdialog), which upstream builds when GTK3 is not found.
GLFW_C    := context init input monitor platform vulkan window egl_context osmesa_context null_init null_monitor \
             null_window null_joystick posix_time posix_thread posix_module x11_init x11_monitor x11_window \
             xkb_unicode glx_context linux_joystick posix_poll
VIEW_SRCS := $(patsubst $(SRC)/%,%,$(wildcard $(SRC)/easy3d/viewer/*.cpp $(SRC)/easy3d/viewer/backends/*.cpp \
               $(SRC)/easy3d/gui/*.cpp $(SRC)/easy3d/util/dialogs/dialogs_linux.cpp)) $(addprefix 3rd_party/glfw/src/,$(addsuffix .c,$(GLFW_C)))
VIEW_OBJS := $(addprefix $(OUT)/obj/,$(addsuffix .o,$(basename $(VIEW_SRCS))))

$(OUT)/libeasy3d_viewer.a: $(VIEW_OBJS)
	rm -f $@
	$(AR) rcs $@ $^

$(OUT)/obj/easy3d/viewer/%.o: EXTRA_FLAGS := -I$(SRC)/3rd_party/glew/include -DEASY3D_BACKEND_OPENGL -DGLEW_NO_GLU -DEASY3D_OPENGL_X11
$(OUT)/obj/easy3d/gui/%.o:    EXTRA_FLAGS := -I$(SRC)/3rd_party/glew/include -DEASY3D_BACKEND_OPENGL -DGLEW_NO_GLU
$(OUT)/obj/3rd_party/glfw/%.o: EXTRA_FLAGS := -D_GLFW_X11 -D_DEFAULT_SOURCE -I$(SRC)/3rd_party/glfw/include -I$(SRC)/3rd_party/glfw/src

$(OUT)/libeasy3d_renderer.a: $(REND_OBJS)
	rm -f $@
	$(AR) rcs $@ $^

$(OUT)/obj/easy3d/renderer/%.o: EXTRA_FLAGS := -I$(SRC)/3rd_party/glew/include -DGLEW_BUILD -DEASY3D_BACKEND_OPENGL -DGLEW_NO_GLU

$(OUT)/libeasy3d_algo.a: $(ALGO_OBJS)
	rm -f $@
	$(AR) rcs $@ $^

# The private include directories and definitions the 3rd_party CMakeLists give each module.
$(OUT)/obj/3rd_party/ransac/%.o:        EXTRA_FLAGS := -I$(SRC)/3rd_party/ransac
$(OUT)/obj/easy3d/algo/%.o:             EXTRA_FLAGS := -I$(SRC)/3rd_party/eigen -I$(SRC)/3rd_party/ransac
$(OUT)/obj/3rd_party/glutess/%.o:       EXTRA_FLAGS := -I$(SRC)/3rd_party/glutess
$(OUT)/obj/3rd_party/opcode/%.o:        EXTRA_FLAGS := -I$(SRC)/3rd_party/opcode
$(OUT)/obj/3rd_party/polypartition/%.o: EXTRA_FLAGS := -I$(SRC)/3rd_party/polypartition
$(OUT)/obj/3rd_party/triangle/%.o:      EXTRA_FLAGS := -DTRILIBRARY
$(OUT)/obj/3rd_party/tetgen/%.o:        EXTRA_FLAGS := -DTETLIBRARY

$(OUT)/libeasy3d.a: $(OBJS)
	rm -f $@
	$(AR) rcs $@ $^

# LASzip's decoders reconstruct values with modular delta coding done in signed 32-bit int
# (IntegerCompressor::decompress/readCorrector, then `x += diff` in the item readers), so the
# wraparound is the format's intended arithmetic, matching the encoder. UBSan's
# signed-integer-overflow check fires on almost every mutated .laz there and stops the fuzzer before
# it gets deeper into the decoder, so only that one check is relaxed, only on these files; ASan and
# the rest of UBSan stay on and halting.
LASZIP_WRAP_OBJS := $(addprefix $(OUT)/obj/3rd_party/lastools/LASzip/src/,integercompressor.o \
  lasreaditemcompressed_v1.o lasreaditemcompressed_v2.o lasreaditemcompressed_v3.o lasreaditemcompressed_v4.o)
$(LASZIP_WRAP_OBJS): EXTRA_FLAGS := -fno-sanitize=signed-integer-overflow
$(LASZIP_WRAP_OBJS): $(SRC)/mayhem/Makefile

$(OUT)/obj/%.o: $(SRC)/%.cpp $(OUT)/flags.txt $(OUT)/gen/easy3d_defs.h
	@mkdir -p $(dir $@)
	$(CXX) -std=c++17 $(FLAGS) $(EXTRA_FLAGS) $(INCLUDES) $(DEFINES) -w -c $< -o $@

$(OUT)/obj/%.o: $(SRC)/%.cxx $(OUT)/flags.txt $(OUT)/gen/easy3d_defs.h
	@mkdir -p $(dir $@)
	$(CXX) -std=c++17 $(FLAGS) $(EXTRA_FLAGS) $(INCLUDES) $(DEFINES) -w -c $< -o $@

$(OUT)/obj/%.o: $(SRC)/%.c $(OUT)/flags.txt
	@mkdir -p $(dir $@)
	$(CC) $(FLAGS) $(EXTRA_FLAGS) -I$(SRC)/3rd_party/rply -w -c $< -o $@

# The definitions easy3d/util/CMakeLists.txt attaches to easy3d_util (PUBLIC), and the export header
# CMake's generate_export_header would write (empty for a static build).
$(OUT)/gen/easy3d_defs.h:
	@mkdir -p $(OUT)/gen/easy3d/util
	printf '#define EASY3D_UTIL_EXPORT\n' > $(OUT)/gen/easy3d/util/export.h
	printf '%s\n' \
	  '#define Easy3D_VERSION_MAJOR 3' '#define Easy3D_VERSION_MINOR 0' '#define Easy3D_VERSION_PATCH 1' \
	  '#define Easy3D_VERSION_STRING "3.0.1"' '#define Easy3D_VERSION_NUMBER 1030001' \
	  '#define ELPP_FEATURE_ALL' '#define ELPP_STL_LOGGING' '#define ELPP_THREAD_SAFE' \
	  '#define ELPP_NO_DEFAULT_LOG_FILE' '#define ELPP_DISABLE_DEFAULT_CRASH_HANDLING' \
	  '#define Easy3D_RESOURCE_DIR "$(SRC)/resources"' > $@

$(OUT)/gen/easy3d/algo/export.h:
	@mkdir -p $(dir $@)
	printf '#define EASY3D_ALGO_EXPORT\n' > $@
$(ALGO_OBJS): $(OUT)/gen/easy3d/algo/export.h

# Rebuild everything when the flags change (build.sh rewrites flags.txt only when they differ).
$(OUT)/flags.txt: ;

.PHONY: all algo renderer viewer
