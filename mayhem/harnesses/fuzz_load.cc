// Easy3D file-loader harness. One source, one binary per format: build.sh compiles it with
//   -DFUZZ_KIND=<loader>  -DFUZZ_EXT="\".ext\""
// The public loaders (PointCloudIO/SurfaceMeshIO/PolyMeshIO/GraphIO::load, ImageIO::load,
// io::PointCloudIO_ptx) take a file path and dispatch on its extension, so each input is written to
// a private temp file with that extension (in $TMPDIR) and loaded through the public API.
//
// State kept across inputs: only the logging configuration (set once, never changed by an input)
// and, for the settings target, the global rendering settings, which are restored to their
// defaults before every input.
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <exception>
#include <sstream>
#include <string>
#include <vector>
#include <unistd.h>

#include <easy3d/util/logging.h>
#include <easy3d/util/setting.h>
#include <easy3d/core/point_cloud.h>
#include <easy3d/core/surface_mesh.h>
#include <easy3d/core/poly_mesh.h>
#include <easy3d/core/graph.h>
#include <easy3d/fileio/point_cloud_io.h>
#include <easy3d/fileio/point_cloud_io_ptx.h>
#include <easy3d/fileio/surface_mesh_io.h>
#include <easy3d/fileio/poly_mesh_io.h>
#include <easy3d/fileio/graph_io.h>
#include <easy3d/fileio/image_io.h>

#define KIND_POINT_CLOUD 1
#define KIND_SURFACE_MESH 2
#define KIND_POLY_MESH 3
#define KIND_PLY_ALL 4
#define KIND_IMAGE 5
#define KIND_PTX 6
#define KIND_SETTING 7

#ifndef FUZZ_KIND
#error "define FUZZ_KIND"
#endif
#ifndef FUZZ_EXT
#define FUZZ_EXT ".bin"
#endif

using namespace easy3d;

static std::string g_default_settings;

extern "C" int LLVMFuzzerInitialize(int *, char ***) {
    // No console or file logging: every load logs at INFO and that would dominate the exec time.
    logging::initialize(false, false, false, false, "", 0);
#if FUZZ_KIND == KIND_SETTING
    std::ostringstream out;
    setting::save(out);
    g_default_settings = out.str();
#endif
    return 0;
}

static std::string write_temp(const uint8_t *data, size_t size) {
    const char *dir = getenv("TMPDIR");
    std::string path = std::string(dir && *dir ? dir : "/tmp") + "/easy3d_fuzz_XXXXXX" FUZZ_EXT;
    std::vector<char> buf(path.begin(), path.end());
    buf.push_back('\0');
    int fd = mkstemps(buf.data(), (int)strlen(FUZZ_EXT));
    if (fd < 0) return std::string();
    size_t off = 0;
    while (off < size) {
        ssize_t n = write(fd, data + off, size - off);
        if (n <= 0) { close(fd); unlink(buf.data()); return std::string(); }
        off += (size_t)n;
    }
    close(fd);
    return std::string(buf.data());
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
#if FUZZ_KIND == KIND_SETTING
    // setting::load documents that invalid JSON or incompatible value types throw.
    {
        std::istringstream reset(g_default_settings);
        setting::load(reset);
    }
    try {
        std::istringstream in(std::string(reinterpret_cast<const char *>(data), size));
        setting::load(in);
        std::ostringstream out;
        setting::save(out);
    } catch (const std::exception &) {
    }
    return 0;
#else
#ifdef FUZZ_SKIP_TRILIST_HANG
    // Known upstream bug: io::load_trilist loops `while (!input.eof())`, so once a token fails to
    // parse (fail bit set before EOF) it never terminates. Replay the same stream reads here and
    // skip inputs that would hang, so the fuzzer can explore the rest of the loader and the mesh
    // builder instead of timing out on almost every mutation.
    {
        std::istringstream in(std::string(reinterpret_cast<const char *>(data), size));
        float v;
        while (!in.eof()) {
            in >> v;
            if (in.fail() && !in.eof()) return 0;
        }
    }
#endif
    std::string path = write_temp(data, size);
    if (path.empty()) return 0;
#if FUZZ_KIND == KIND_POINT_CLOUD
    auto cloud = PointCloudIO::load(path);
#elif FUZZ_KIND == KIND_SURFACE_MESH
#ifdef FUZZ_CATCH_JSON
    // GeoJSON is parsed with nlohmann::json, which throws on malformed JSON before Easy3D sees it.
    try { auto mesh = SurfaceMeshIO::load(path); } catch (const std::exception &) {}
#else
    auto mesh = SurfaceMeshIO::load(path);
#endif
#elif FUZZ_KIND == KIND_POLY_MESH
    auto mesh = PolyMeshIO::load(path);
#elif FUZZ_KIND == KIND_PLY_ALL
    // One PLY parser (io::PlyReader + rply), three consumers.
    { auto cloud = PointCloudIO::load(path); }
    { auto mesh = SurfaceMeshIO::load(path); }
    { auto graph = GraphIO::load(path); }
#elif FUZZ_KIND == KIND_IMAGE
    std::vector<unsigned char> pixels;
    int w = 0, h = 0, c = 0;
    ImageIO::load(path, pixels, w, h, c, 0, true);
    pixels.clear();
    ImageIO::load(path, pixels, w, h, c, 4, false);
#elif FUZZ_KIND == KIND_PTX
    {
        io::PointCloudIO_ptx reader(path);
        for (int i = 0; i < 16; ++i) {
            auto cloud = reader.load_next();
            if (!cloud) break;
        }
    }
#else
#error "unknown FUZZ_KIND"
#endif
    unlink(path.c_str());
    return 0;
#endif
}
