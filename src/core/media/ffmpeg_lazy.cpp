#include "ffmpeg_lazy.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QMutex>
#include <QStringList>

#include <dlfcn.h>

namespace Zalos::Core::Media {

namespace {

QStringList searchDirs() {
    QStringList dirs;
    const QString appDir = QCoreApplication::applicationDirPath();
    if (!appDir.isEmpty()) {
        dirs << QDir(appDir).filePath(QStringLiteral("../lib/qt6-fallback/lib"));
        dirs << QDir(appDir).filePath(QStringLiteral("../lib/zalos/qt6/lib"));
        dirs << QDir(appDir).filePath(QStringLiteral("../lib64/zalos/qt6/lib"));
        dirs << QDir(appDir).filePath(QStringLiteral("../lib"));
    }
    const QString envRoot = qEnvironmentVariable("ZALOS_FFMPEG_ROOT");
    if (!envRoot.isEmpty()) dirs << QDir(envRoot).filePath(QStringLiteral("lib"));
    dirs << QStringLiteral("/opt/ffmpeg/lib");
    dirs << QStringLiteral("/opt/qt6/lib");
    return dirs;
}

void* openLib(const char* const* names) {
    const QStringList dirs = searchDirs();
    for (int i = 0; names[i] != nullptr; ++i) {
        for (const QString& dir : dirs) {
            const QString path = QDir(dir).filePath(QString::fromLatin1(names[i]));
            if (!QFileInfo::exists(path)) continue;
            if (void* handle = dlopen(path.toUtf8().constData(), RTLD_LAZY | RTLD_LOCAL)) return handle;
        }
    }
    for (int i = 0; names[i] != nullptr; ++i) {
        if (void* handle = dlopen(names[i], RTLD_LAZY | RTLD_LOCAL)) return handle;
    }
    return nullptr;
}

template <typename Fn>
bool bindSym(void* handle, const char* name, Fn& out) {
    void* sym = dlsym(handle, name);
    if (!sym) return false;
    out = reinterpret_cast<Fn>(sym);
    return true;
}

FFmpegApi loadOnce() {
    FFmpegApi api;
    static const char* const kUtilNames[] = {"libavutil.so.61", "libavutil.so.60", "libavutil.so.59", "libavutil.so", nullptr};
    static const char* const kSwrNames[] = {"libswresample.so.7", "libswresample.so.6", "libswresample.so.5", "libswresample.so", nullptr};
    static const char* const kSwsNames[] = {"libswscale.so.10", "libswscale.so.9", "libswscale.so.8", "libswscale.so", nullptr};
    static const char* const kCodecNames[] = {"libavcodec.so.63", "libavcodec.so.62", "libavcodec.so.61", "libavcodec.so", nullptr};
    static const char* const kFormatNames[] = {"libavformat.so.63", "libavformat.so.62", "libavformat.so.61", "libavformat.so", nullptr};

    void* util = openLib(kUtilNames);
    void* swr = openLib(kSwrNames);
    void* sws = openLib(kSwsNames);
    void* codec = openLib(kCodecNames);
    void* format = openLib(kFormatNames);
    if (!util || !swr || !sws || !codec || !format) {
        api.error = QStringLiteral("ffmpeg_missing");
        return api;
    }

    bool ok = true;
    ok = ok && bindSym(format, "avformat_alloc_context", api.avformat_alloc_context);
    ok = ok && bindSym(format, "avformat_alloc_output_context2", api.avformat_alloc_output_context2);
    ok = ok && bindSym(format, "avformat_free_context", api.avformat_free_context);
    ok = ok && bindSym(format, "avformat_open_input", api.avformat_open_input);
    ok = ok && bindSym(format, "avformat_close_input", api.avformat_close_input);
    ok = ok && bindSym(format, "avformat_find_stream_info", api.avformat_find_stream_info);
    ok = ok && bindSym(format, "avformat_new_stream", api.avformat_new_stream);
    ok = ok && bindSym(format, "avformat_write_header", api.avformat_write_header);
    ok = ok && bindSym(format, "av_write_trailer", api.av_write_trailer);
    ok = ok && bindSym(format, "av_interleaved_write_frame", api.av_interleaved_write_frame);
    ok = ok && bindSym(format, "av_read_frame", api.av_read_frame);
    ok = ok && bindSym(format, "av_seek_frame", api.av_seek_frame);
    ok = ok && bindSym(format, "av_find_best_stream", api.av_find_best_stream);
    ok = ok && bindSym(format, "avio_alloc_context", api.avio_alloc_context);
    ok = ok && bindSym(format, "avio_context_free", api.avio_context_free);
    ok = ok && bindSym(format, "avio_open", api.avio_open);
    ok = ok && bindSym(format, "avio_closep", api.avio_closep);

    ok = ok && bindSym(codec, "avcodec_find_decoder", api.avcodec_find_decoder);
    ok = ok && bindSym(codec, "avcodec_find_encoder", api.avcodec_find_encoder);
    ok = ok && bindSym(codec, "avcodec_alloc_context3", api.avcodec_alloc_context3);
    ok = ok && bindSym(codec, "avcodec_free_context", api.avcodec_free_context);
    ok = ok && bindSym(codec, "avcodec_parameters_to_context", api.avcodec_parameters_to_context);
    ok = ok && bindSym(codec, "avcodec_parameters_from_context", api.avcodec_parameters_from_context);
    ok = ok && bindSym(codec, "avcodec_open2", api.avcodec_open2);
    ok = ok && bindSym(codec, "avcodec_send_packet", api.avcodec_send_packet);
    ok = ok && bindSym(codec, "avcodec_receive_frame", api.avcodec_receive_frame);
    ok = ok && bindSym(codec, "avcodec_send_frame", api.avcodec_send_frame);
    ok = ok && bindSym(codec, "avcodec_receive_packet", api.avcodec_receive_packet);
    ok = ok && bindSym(codec, "avcodec_flush_buffers", api.avcodec_flush_buffers);
    ok = ok && bindSym(codec, "av_packet_alloc", api.av_packet_alloc);
    ok = ok && bindSym(codec, "av_packet_free", api.av_packet_free);
    ok = ok && bindSym(codec, "av_packet_unref", api.av_packet_unref);
    ok = ok && bindSym(codec, "av_packet_move_ref", api.av_packet_move_ref);
    ok = ok && bindSym(codec, "av_packet_rescale_ts", api.av_packet_rescale_ts);

    ok = ok && bindSym(util, "av_frame_alloc", api.av_frame_alloc);
    ok = ok && bindSym(util, "av_frame_free", api.av_frame_free);
    ok = ok && bindSym(util, "av_frame_unref", api.av_frame_unref);
    ok = ok && bindSym(util, "av_frame_get_buffer", api.av_frame_get_buffer);
    ok = ok && bindSym(util, "av_frame_make_writable", api.av_frame_make_writable);
    bindSym(util, "av_frame_get_best_effort_timestamp", api.av_frame_get_best_effort_timestamp);
    ok = ok && bindSym(util, "av_malloc", api.av_malloc);
    ok = ok && bindSym(util, "av_free", api.av_free);
    ok = ok && bindSym(util, "av_channel_layout_default", api.av_channel_layout_default);
    ok = ok && bindSym(util, "av_channel_layout_uninit", api.av_channel_layout_uninit);
    ok = ok && bindSym(util, "av_channel_layout_copy", api.av_channel_layout_copy);
    ok = ok && bindSym(util, "av_rescale_q", api.av_rescale_q);
    ok = ok && bindSym(util, "av_strerror", api.av_strerror);
    ok = ok && bindSym(util, "av_dict_set", api.av_dict_set);
    ok = ok && bindSym(util, "av_dict_free", api.av_dict_free);

    ok = ok && bindSym(swr, "swr_alloc_set_opts2", api.swr_alloc_set_opts2);
    ok = ok && bindSym(swr, "swr_init", api.swr_init);
    ok = ok && bindSym(swr, "swr_free", api.swr_free);
    ok = ok && bindSym(swr, "swr_convert", api.swr_convert);
    ok = ok && bindSym(swr, "swr_get_delay", api.swr_get_delay);

    ok = ok && bindSym(sws, "sws_getContext", api.sws_getContext);
    ok = ok && bindSym(sws, "sws_freeContext", api.sws_freeContext);
    ok = ok && bindSym(sws, "sws_scale", api.sws_scale);

    if (!ok) {
        api.error = QStringLiteral("ffmpeg_symbols_missing");
        return api;
    }
    api.loaded = true;
    return api;
}

}

const FFmpegApi& loadFFmpeg() {
    static QMutex mutex;
    static FFmpegApi api;
    static bool attempted = false;
    QMutexLocker lock(&mutex);
    if (!attempted) {
        attempted = true;
        api = loadOnce();
    }
    return api;
}

bool ffmpegAvailable() {
    if (qEnvironmentVariableIsSet("ZALOS_NO_MULTIMEDIA")) return false;
    return loadFFmpeg().loaded;
}

}
