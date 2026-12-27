#include "z_media_player.h"

#include "ffmpeg_lazy.h"
#include "miniaudio_engine.h"
#include "network/safe_network_access_manager.h"
#include "z_video_frame.h"

#include <QMetaObject>
#include <QNetworkReply>
#include <QNetworkRequest>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>
#include <deque>

namespace Zalos::Core::Media {

namespace {

constexpr int kOutSampleRate = 48000;
constexpr int kOutChannels = 2;
constexpr size_t kMaxRingSamples = kOutSampleRate * kOutChannels / 2;

struct RingBuffer {
    std::mutex mutex;
    std::vector<float> buf;
    size_t readPos{0};
    size_t writePos{0};
    size_t count{0};
    quint64 framesConsumed{0};

    explicit RingBuffer(size_t capacity) : buf(capacity, 0.0f) {}

    void clear() {
        std::lock_guard lock(mutex);
        readPos = writePos = count = 0;
        framesConsumed = 0;
    }

    size_t freeSpace() const { return buf.size() - count; }

    size_t push(const float* data, size_t samples) {
        std::lock_guard lock(mutex);
        const size_t n = std::min(samples, buf.size() - count);
        for (size_t i = 0; i < n; ++i) {
            buf[writePos] = data[i];
            writePos = (writePos + 1) % buf.size();
        }
        count += n;
        return n;
    }

    size_t pop(float* out, size_t samples, float gain, bool paused) {
        std::lock_guard lock(mutex);
        if (paused) return 0;
        const size_t n = std::min(samples, count);
        for (size_t i = 0; i < n; ++i) {
            out[i] = buf[readPos] * gain;
            readPos = (readPos + 1) % buf.size();
        }
        count -= n;
        framesConsumed += n / kOutChannels;
        return n;
    }

    size_t available() {
        std::lock_guard lock(mutex);
        return count;
    }

    quint64 consumed() {
        std::lock_guard lock(mutex);
        return framesConsumed;
    }
};

struct MemoryReader {
    const uchar* data{nullptr};
    int64_t size{0};
    int64_t pos{0};
};

int readMemory(void* opaque, uint8_t* buf, int bufSize) {
    auto* r = static_cast<MemoryReader*>(opaque);
    if (!r || !r->data || r->pos >= r->size) return AVERROR_EOF;
    const int64_t n = std::min<int64_t>(bufSize, r->size - r->pos);
    std::memcpy(buf, r->data + r->pos, size_t(n));
    r->pos += n;
    return int(n);
}

int64_t seekMemory(void* opaque, int64_t offset, int whence) {
    auto* r = static_cast<MemoryReader*>(opaque);
    if (!r) return -1;
    if (whence == AVSEEK_SIZE) return r->size;
    int64_t target = r->pos;
    if (whence == SEEK_SET) target = offset;
    else if (whence == SEEK_CUR) target = r->pos + offset;
    else if (whence == SEEK_END) target = r->size + offset;
    else return -1;
    if (target < 0 || target > r->size) return -1;
    r->pos = target;
    return target;
}

ZVideoFrame::ColorSpace toColorSpace(enum AVColorSpace cs) {
    switch (cs) {
    case AVCOL_SPC_BT709: return ZVideoFrame::ColorSpace::BT709;
    case AVCOL_SPC_BT470BG:
    case AVCOL_SPC_SMPTE170M: return ZVideoFrame::ColorSpace::BT601;
    default: return ZVideoFrame::ColorSpace::Undefined;
    }
}

ZVideoFrame::ColorRange toColorRange(enum AVColorRange cr) {
    return cr == AVCOL_RANGE_JPEG ? ZVideoFrame::ColorRange::Full : ZVideoFrame::ColorRange::Limited;
}

QString ffError(const FFmpegApi& api, int code) {
    char buf[128]{};
    if (api.av_strerror && api.av_strerror(code, buf, sizeof(buf)) == 0) {
        return QString::fromUtf8(buf);
    }
    return QStringLiteral("media_error_%1").arg(code);
}

}

ZMediaPlayer::ZMediaPlayer(QObject* parent) : QObject(parent) {}

ZMediaPlayer::~ZMediaPlayer() {
    cancelDownload();
    stopWorker();
}

void ZMediaPlayer::setSource(const QUrl& source) {
    if (m_source == source) return;
    stop();
    m_source = source;
    m_cachedMemory.clear();
    m_positionMs.store(0);
    m_durationMs.store(0);
    m_seekable.store(false);
    m_error = NoError;
    m_errorString.clear();
    emit errorChanged();
    emit durationChanged(0);
    emit positionChanged(0);
    emit seekableChanged();
    emit sourceChanged();
    setStatus(source.isEmpty() ? NoMedia : LoadedMedia);
}

void ZMediaPlayer::setMuted(bool muted) {
    if (m_muted.exchange(muted) == muted) return;
    emit mutedChanged();
}

void ZMediaPlayer::setVolume(qreal volume) {
    const double clamped = std::clamp(double(volume), 0.0, 1.0);
    if (qFuzzyCompare(1.0 + m_volume.load(), 1.0 + clamped)) return;
    m_volume.store(clamped);
    emit volumeChanged();
}

void ZMediaPlayer::setPlaybackRate(qreal rate) {
    const double clamped = std::clamp(double(rate), 0.25, 4.0);
    if (qFuzzyCompare(m_playbackRate.load(), clamped)) return;
    m_playbackRate.store(clamped);
    emit playbackRateChanged();
}

void ZMediaPlayer::setLoops(int loops) {
    if (m_loops.exchange(loops) == loops) return;
    emit loopsChanged();
}

void ZMediaPlayer::setPosition(qint64 positionMs) {
    const qint64 target = qMax<qint64>(0, positionMs);
    m_positionMs.store(target);
    m_seekTargetMs.store(target);
    m_wakeCv.notify_all();
    emit positionChanged(target);
}

ZVideoSink* ZMediaPlayer::resolvedSink() const {
    if (!m_videoOutput) return nullptr;
    if (auto* direct = qobject_cast<ZVideoSink*>(m_videoOutput.data())) return direct;
    const QVariant prop = m_videoOutput->property("videoSink");
    return prop.value<ZVideoSink*>();
}

void ZMediaPlayer::setVideoOutput(QObject* output) {
    if (m_videoOutput.data() == output) return;
    m_videoOutput = output;
    m_sink = resolvedSink();
    emit videoOutputChanged();
}

void ZMediaPlayer::setState(PlaybackState state) {
    if (m_playbackState == state) return;
    m_playbackState = state;
    emit playbackStateChanged(state);
}

void ZMediaPlayer::setStatus(MediaStatus status) {
    if (m_mediaStatus == status) return;
    m_mediaStatus = status;
    emit mediaStatusChanged(status);
}

void ZMediaPlayer::setError(Error err, const QString& text) {
    m_error = err;
    m_errorString = text;
    emit errorChanged();
    if (err != NoError) {
        setStatus(InvalidMedia);
        emit errorOccurred(err, text);
    }
}

void ZMediaPlayer::cancelDownload() {
    if (m_reply) {
        m_reply->abort();
        m_reply->deleteLater();
        m_reply = nullptr;
    }
}

void ZMediaPlayer::stopWorker() {
    ++m_generation;
    m_stopFlag.store(true);
    m_paused.store(false);
    m_wakeCv.notify_all();
    if (m_worker.joinable()) m_worker.join();
    m_stopFlag.store(false);
}

void ZMediaPlayer::fetchRemote(const QUrl& url) {
    cancelDownload();
    if (!m_nam) m_nam = new Network::SafeNetworkAccessManager(this);
    setStatus(LoadingMedia);
    QNetworkRequest req(url);
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    req.setTransferTimeout(20000);
    m_reply = m_nam->get(req);
    QNetworkReply* reply = m_reply.data();
    const quint64 gen = m_generation.load();
    connect(reply, &QNetworkReply::finished, this, [this, reply, gen]() {
        if (m_reply == reply) m_reply = nullptr;
        reply->deleteLater();
        if (gen != m_generation.load() || m_playbackState == StoppedState) return;
        if (reply->error() != QNetworkReply::NoError) {
            setState(StoppedState);
            setError(ResourceError, reply->errorString());
            return;
        }
        m_cachedMemory = reply->readAll();
        if (m_cachedMemory.isEmpty()) {
            setState(StoppedState);
            setError(ResourceError, QStringLiteral("empty_media"));
            return;
        }
        if (m_playPending) {
            m_playPending = false;
            startWorker(QString(), m_cachedMemory);
        }
    });
}

void ZMediaPlayer::play() {
    if (m_source.isEmpty()) return;
    if (m_playbackState == PausedState && m_worker.joinable()) {
        m_paused.store(false);
        setState(PlayingState);
        m_wakeCv.notify_all();
        return;
    }
    if (m_playbackState == PlayingState && (m_worker.joinable() || m_reply)) return;
    stopWorker();
    m_error = NoError;
    m_errorString.clear();
    emit errorChanged();
    m_sink = resolvedSink();
    m_paused.store(false);
    setState(PlayingState);
    if (m_source.isLocalFile()) {
        startWorker(m_source.toLocalFile(), {});
    } else if (m_source.scheme().isEmpty()) {
        startWorker(m_source.toString(), {});
    } else if (!m_cachedMemory.isEmpty()) {
        startWorker(QString(), m_cachedMemory);
    } else {
        m_playPending = true;
        fetchRemote(m_source);
    }
}

void ZMediaPlayer::pause() {
    if (m_playbackState != PlayingState) return;
    m_paused.store(true);
    m_wakeCv.notify_all();
    setState(PausedState);
}

void ZMediaPlayer::stop() {
    m_playPending = false;
    cancelDownload();
    stopWorker();
    m_positionMs.store(0);
    if (m_sink) m_sink->setVideoFrame(ZVideoFrame());
    setState(StoppedState);
    emit positionChanged(0);
}

void ZMediaPlayer::startWorker(const QString& localPath, QByteArray memoryData) {
    const quint64 gen = ++m_generation;
    m_stopFlag.store(false);
    m_paused.store(false);
    m_seekTargetMs.store(-1);
    setStatus(LoadingMedia);
    m_worker = std::thread(&ZMediaPlayer::workerMain, this, localPath, std::move(memoryData), gen);
}

void ZMediaPlayer::workerMain(QString localPath, QByteArray memoryData, quint64 gen) {
    const FFmpegApi& ff = loadFFmpeg();
    if (!ff.loaded) {
        QMetaObject::invokeMethod(this, [this, gen, err = ff.error]() {
            if (gen != m_generation.load()) return;
            setState(StoppedState);
            setError(ResourceError, err);
        }, Qt::QueuedConnection);
        return;
    }

    AVFormatContext* fmt = nullptr;
    AVIOContext* avio = nullptr;
    MemoryReader reader;
    int openRc = 0;

    if (!localPath.isEmpty()) {
        openRc = ff.avformat_open_input(&fmt, localPath.toUtf8().constData(), nullptr, nullptr);
    } else {
        reader.data = reinterpret_cast<const uchar*>(memoryData.constData());
        reader.size = memoryData.size();
        auto* ioBuf = static_cast<unsigned char*>(ff.av_malloc(65536));
        avio = ff.avio_alloc_context(ioBuf, 65536, 0, &reader, &readMemory, nullptr, &seekMemory);
        fmt = ff.avformat_alloc_context();
        if (!avio || !fmt) {
            if (avio) ff.avio_context_free(&avio);
            if (fmt) ff.avformat_free_context(fmt);
            openRc = AVERROR(ENOMEM);
        } else {
            fmt->pb = avio;
            openRc = ff.avformat_open_input(&fmt, nullptr, nullptr, nullptr);
        }
    }

    auto cleanup = [&]() {
        if (fmt) ff.avformat_close_input(&fmt);
        if (avio) {
            if (avio->buffer) ff.av_free(avio->buffer);
            ff.avio_context_free(&avio);
        }
    };

    if (openRc < 0 || !fmt) {
        cleanup();
        QMetaObject::invokeMethod(this, [this, gen, err = ffError(ff, openRc)]() {
            if (gen != m_generation.load()) return;
            setState(StoppedState);
            setError(ResourceError, err);
        }, Qt::QueuedConnection);
        return;
    }

    if (ff.avformat_find_stream_info(fmt, nullptr) < 0) {
        cleanup();
        QMetaObject::invokeMethod(this, [this, gen]() {
            if (gen != m_generation.load()) return;
            setState(StoppedState);
            setError(FormatError, QStringLiteral("stream_info_failed"));
        }, Qt::QueuedConnection);
        return;
    }

    const AVCodec* audioCodec = nullptr;
    const AVCodec* videoCodec = nullptr;
    const int audioIdx = ff.av_find_best_stream(fmt, AVMEDIA_TYPE_AUDIO, -1, -1, &audioCodec, 0);
    const int videoIdx = ff.av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, &videoCodec, 0);
    if (audioIdx < 0 && videoIdx < 0) {
        cleanup();
        QMetaObject::invokeMethod(this, [this, gen]() {
            if (gen != m_generation.load()) return;
            setState(StoppedState);
            setError(FormatError, QStringLiteral("no_playable_stream"));
        }, Qt::QueuedConnection);
        return;
    }

    AVCodecContext* audioCtx = nullptr;
    AVCodecContext* videoCtx = nullptr;
    SwrContext* swr = nullptr;
    SwsContext* sws = nullptr;
    double swrRate = m_playbackRate.load();
    auto closeCodecs = [&]() {
        if (swr) ff.swr_free(&swr);
        if (sws) ff.sws_freeContext(sws);
        if (audioCtx) ff.avcodec_free_context(&audioCtx);
        if (videoCtx) ff.avcodec_free_context(&videoCtx);
    };

    if (audioIdx >= 0 && audioCodec) {
        audioCtx = ff.avcodec_alloc_context3(audioCodec);
        if (audioCtx && ff.avcodec_parameters_to_context(audioCtx, fmt->streams[audioIdx]->codecpar) >= 0
            && ff.avcodec_open2(audioCtx, audioCodec, nullptr) >= 0) {
            AVChannelLayout outLayout{};
            ff.av_channel_layout_default(&outLayout, kOutChannels);
            const int targetInRate = std::max(8000, int(std::lround(audioCtx->sample_rate * swrRate)));
            if (ff.swr_alloc_set_opts2(&swr, &outLayout, AV_SAMPLE_FMT_FLT, kOutSampleRate,
                                       &audioCtx->ch_layout, audioCtx->sample_fmt, targetInRate, 0, nullptr) < 0
                || ff.swr_init(swr) < 0) {
                ff.swr_free(&swr);
            }
            ff.av_channel_layout_uninit(&outLayout);
        } else {
            ff.avcodec_free_context(&audioCtx);
        }
    }

    if (videoIdx >= 0 && videoCodec) {
        videoCtx = ff.avcodec_alloc_context3(videoCodec);
        if (!videoCtx || ff.avcodec_parameters_to_context(videoCtx, fmt->streams[videoIdx]->codecpar) < 0
            || ff.avcodec_open2(videoCtx, videoCodec, nullptr) < 0) {
            ff.avcodec_free_context(&videoCtx);
        }
    }

    const qint64 durMs = fmt->duration > 0 ? (fmt->duration / (AV_TIME_BASE / 1000)) : 0;
    const bool seekable = durMs > 0;
    m_durationMs.store(durMs);
    m_seekable.store(seekable);
    QMetaObject::invokeMethod(this, [this, gen, durMs]() {
        if (gen != m_generation.load()) return;
        emit durationChanged(durMs);
        emit seekableChanged();
        setStatus(BufferedMedia);
    }, Qt::QueuedConnection);

    RingBuffer ring(kMaxRingSamples);
    Audio::PlaybackStream audioOut;
    if (audioCtx && swr) {
        audioOut.start(kOutSampleRate, kOutChannels, [this, &ring](float* out, quint32 frames) -> quint32 {
            const float gain = m_muted.load() ? 0.0f : float(m_volume.load());
            const size_t popped = ring.pop(out, size_t(frames) * kOutChannels, gain, m_paused.load());
            return quint32(popped / kOutChannels);
        });
    }

    AVPacket* pkt = ff.av_packet_alloc();
    AVFrame* frame = ff.av_frame_alloc();
    auto startClock = std::chrono::steady_clock::now();
    qint64 clockBaseMs = 0;
    qint64 lastReportedMs = -1;
    auto lastEmit = std::chrono::steady_clock::now();
    int loopCount = 0;
    bool eof = false;

    auto emitPos = [&](qint64 ms, bool force) {
        if (!force && m_paused.load()) return;
        m_positionMs.store(ms);
        const auto now = std::chrono::steady_clock::now();
        if (!force && (ms == lastReportedMs || now - lastEmit < std::chrono::milliseconds(60))) return;
        lastReportedMs = ms;
        lastEmit = now;
        QMetaObject::invokeMethod(this, [this, gen, ms]() {
            if (gen == m_generation.load() && (!m_paused.load() || ms == m_positionMs.load())) emit positionChanged(ms);
        }, Qt::QueuedConnection);
    };

    auto refreshSwr = [&]() {
        if (!audioCtx) return;
        const double rate = m_playbackRate.load();
        if (std::abs(rate - swrRate) < 1e-4) return;
        swrRate = rate;
        if (swr) ff.swr_free(&swr);
        AVChannelLayout outLayout{};
        ff.av_channel_layout_default(&outLayout, kOutChannels);
        const int targetInRate = std::max(8000, int(std::lround(audioCtx->sample_rate * swrRate)));
        if (ff.swr_alloc_set_opts2(&swr, &outLayout, AV_SAMPLE_FMT_FLT, kOutSampleRate,
                                   &audioCtx->ch_layout, audioCtx->sample_fmt, targetInRate, 0, nullptr) < 0
            || ff.swr_init(swr) < 0) {
            ff.swr_free(&swr);
        }
        ff.av_channel_layout_uninit(&outLayout);
    };

    auto dispatchVideo = [&](AVFrame* vf) {
        if (!vf || !videoCtx) return;
        const int w = vf->width;
        const int h = vf->height;
        if (w <= 0 || h <= 0) return;
        ZVideoFrame zf;
        if (vf->format == AV_PIX_FMT_YUV420P) {
            zf = ZVideoFrame::fromYuv420p(QSize(w, h), vf->data[0], vf->linesize[0],
                                          vf->data[1], vf->linesize[1],
                                          vf->data[2], vf->linesize[2],
                                          toColorSpace(vf->colorspace), toColorRange(vf->color_range));
        } else if (vf->format == AV_PIX_FMT_NV12) {
            zf = ZVideoFrame::fromNv12(QSize(w, h), vf->data[0], vf->linesize[0],
                                       vf->data[1], vf->linesize[1],
                                       toColorSpace(vf->colorspace), toColorRange(vf->color_range));
        } else {
            sws = ff.sws_getContext(w, h, static_cast<AVPixelFormat>(vf->format), w, h, AV_PIX_FMT_YUV420P,
                                    SWS_BILINEAR, nullptr, nullptr, nullptr);
            if (sws) {
                ZVideoFrame dst(QSize(w, h), ZVideoFrame::PixelFormat::YUV420P,
                                toColorSpace(vf->colorspace), toColorRange(vf->color_range));
                uint8_t* dstData[3] = {dst.writableBits(0), dst.writableBits(1), dst.writableBits(2)};
                int dstStride[3] = {dst.bytesPerLine(0), dst.bytesPerLine(1), dst.bytesPerLine(2)};
                ff.sws_scale(sws, vf->data, vf->linesize, 0, h, dstData, dstStride);
                ff.sws_freeContext(sws);
                sws = nullptr;
                zf = dst;
            }
        }
        if (!zf.isValid()) return;
        QPointer<ZVideoSink> sink = m_sink;
        if (!sink) return;
        QMetaObject::invokeMethod(sink.data(), [sink, zf]() {
            if (sink) sink->setVideoFrame(zf);
        }, Qt::QueuedConnection);
    };

    while (!m_stopFlag.load()) {
        if (m_paused.load()) {
            const qint64 seekReq = m_seekTargetMs.exchange(-1);
            if (seekReq >= 0) {
                const int64_t ts = seekReq * (AV_TIME_BASE / 1000);
                ff.av_seek_frame(fmt, -1, ts, AVSEEK_FLAG_BACKWARD);
                if (audioCtx) ff.avcodec_flush_buffers(audioCtx);
                if (videoCtx) ff.avcodec_flush_buffers(videoCtx);
                ring.clear();
                clockBaseMs = seekReq;
                startClock = std::chrono::steady_clock::now();
                eof = false;
                emitPos(seekReq, true);
            }
            std::unique_lock lock(m_wakeMutex);
            m_wakeCv.wait_for(lock, std::chrono::milliseconds(40));
            startClock = std::chrono::steady_clock::now();
            clockBaseMs = m_positionMs.load();
            continue;
        }

        const qint64 seekReq = m_seekTargetMs.exchange(-1);
        if (seekReq >= 0) {
            const int64_t ts = seekReq * (AV_TIME_BASE / 1000);
            ff.av_seek_frame(fmt, -1, ts, AVSEEK_FLAG_BACKWARD);
            if (audioCtx) ff.avcodec_flush_buffers(audioCtx);
            if (videoCtx) ff.avcodec_flush_buffers(videoCtx);
            ring.clear();
            clockBaseMs = seekReq;
            startClock = std::chrono::steady_clock::now();
            eof = false;
            emitPos(seekReq, true);
        }

        refreshSwr();

        if (audioOut.isRunning() && ring.available() > kMaxRingSamples * 3 / 4) {
            std::unique_lock lock(m_wakeMutex);
            m_wakeCv.wait_for(lock, std::chrono::milliseconds(10));
            if (durMs > 0) {
                const qint64 playedMs = clockBaseMs + qint64(double(ring.consumed()) * 1000.0 * swrRate / kOutSampleRate);
                emitPos(std::min(durMs, playedMs), false);
            }
            continue;
        }

        const int readRc = ff.av_read_frame(fmt, pkt);
        if (readRc < 0) {
            if (!eof) {
                eof = true;
                if (audioCtx) ff.avcodec_send_packet(audioCtx, nullptr);
                if (videoCtx) ff.avcodec_send_packet(videoCtx, nullptr);
            }
            if (audioOut.isRunning() && ring.available() > 0) {
                std::unique_lock lock(m_wakeMutex);
                m_wakeCv.wait_for(lock, std::chrono::milliseconds(15));
                continue;
            }
            const int maxLoops = m_loops.load();
            if (maxLoops == Infinite || loopCount + 1 < maxLoops) {
                ++loopCount;
                ff.av_seek_frame(fmt, -1, 0, AVSEEK_FLAG_BACKWARD);
                if (audioCtx) ff.avcodec_flush_buffers(audioCtx);
                if (videoCtx) ff.avcodec_flush_buffers(videoCtx);
                ring.clear();
                clockBaseMs = 0;
                startClock = std::chrono::steady_clock::now();
                eof = false;
                continue;
            }
            emitPos(durMs > 0 ? durMs : m_positionMs.load(), true);
            break;
        }

        if (pkt->stream_index == audioIdx && audioCtx && swr) {
            if (ff.avcodec_send_packet(audioCtx, pkt) >= 0) {
                while (ff.avcodec_receive_frame(audioCtx, frame) >= 0 && !m_stopFlag.load()) {
                    const int maxOut = std::max(256, int(std::ceil(frame->nb_samples * double(kOutSampleRate)
                                                                   / std::max(1.0, audioCtx->sample_rate * swrRate))) + 32);
                    std::vector<float> pcm(size_t(maxOut) * kOutChannels);
                    uint8_t* dst[1] = {reinterpret_cast<uint8_t*>(pcm.data())};
                    const int converted = ff.swr_convert(swr, dst, maxOut,
                                                         const_cast<const uint8_t**>(frame->data), frame->nb_samples);
                    if (converted > 0) {
                        size_t offset = 0;
                        const size_t total = size_t(converted) * kOutChannels;
                        while (offset < total && !m_stopFlag.load() && m_seekTargetMs.load() < 0) {
                            const size_t pushed = ring.push(pcm.data() + offset, total - offset);
                            offset += pushed;
                            if (offset < total) {
                                std::unique_lock lock(m_wakeMutex);
                                m_wakeCv.wait_for(lock, std::chrono::milliseconds(8));
                            }
                        }
                    }
                    const qint64 ptsMs = frame->pts != AV_NOPTS_VALUE
                        ? ff.av_rescale_q(frame->pts, fmt->streams[audioIdx]->time_base, AVRational{1, 1000})
                        : m_positionMs.load();
                    if (!audioOut.isRunning()) {
                        const qint64 clockMs = clockBaseMs + std::chrono::duration_cast<std::chrono::milliseconds>(
                            (std::chrono::steady_clock::now() - startClock) * swrRate).count();
                        const qint64 waitMs = ptsMs - clockMs;
                        if (waitMs > 2 && waitMs < 2000) {
                            std::unique_lock lock(m_wakeMutex);
                            m_wakeCv.wait_for(lock, std::chrono::milliseconds(std::min<qint64>(waitMs, 500)));
                        }
                        if (!m_stopFlag.load() && !m_paused.load() && m_seekTargetMs.load() < 0) emitPos(ptsMs, false);
                    } else {
                        const qint64 playedMs = clockBaseMs + qint64(double(ring.consumed()) * 1000.0 * swrRate / kOutSampleRate);
                        emitPos(durMs > 0 ? std::min(durMs, playedMs) : playedMs, false);
                    }
                    ff.av_frame_unref(frame);
                }
            }
        } else if (pkt->stream_index == videoIdx && videoCtx) {
            if (ff.avcodec_send_packet(videoCtx, pkt) >= 0) {
                while (ff.avcodec_receive_frame(videoCtx, frame) >= 0 && !m_stopFlag.load()) {
                    const qint64 ptsMs = frame->pts != AV_NOPTS_VALUE
                        ? ff.av_rescale_q(frame->pts, fmt->streams[videoIdx]->time_base, AVRational{1, 1000})
                        : 0;
                    const qint64 clockMs = audioOut.isRunning()
                        ? (clockBaseMs + qint64(double(ring.consumed()) * 1000.0 * swrRate / kOutSampleRate))
                        : (clockBaseMs + std::chrono::duration_cast<std::chrono::milliseconds>(
                               (std::chrono::steady_clock::now() - startClock) * swrRate).count());
                    const qint64 waitMs = ptsMs - clockMs;
                    if (waitMs > 2 && waitMs < 2000) {
                        std::unique_lock lock(m_wakeMutex);
                        m_wakeCv.wait_for(lock, std::chrono::milliseconds(std::min<qint64>(waitMs, 500)));
                    }
                    if (!m_stopFlag.load() && !m_paused.load() && m_seekTargetMs.load() < 0) {
                        dispatchVideo(frame);
                        if (!audioOut.isRunning()) emitPos(ptsMs, false);
                    }
                    ff.av_frame_unref(frame);
                }
            }
        }
        ff.av_packet_unref(pkt);
    }

    audioOut.stop();
    if (frame) ff.av_frame_free(&frame);
    if (pkt) ff.av_packet_free(&pkt);
    closeCodecs();
    cleanup();

    if (!m_stopFlag.load()) {
        QMetaObject::invokeMethod(this, [this, gen]() {
            if (gen != m_generation.load()) return;
            setStatus(EndOfMedia);
            setState(StoppedState);
        }, Qt::QueuedConnection);
    }
}

}
