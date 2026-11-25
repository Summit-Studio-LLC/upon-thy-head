// Host stand-in for the JNI and whisper.cpp calls that speech() makes, so a silence-finder
// failure can be shown without a phone or the real model. tool/whisper_glue_test.sh compiles
// this against the real uth_whisper.cpp. The finder stub returns null, then no segments, then
// one segment. A null result is a failure (the recording stays); an empty array is a silent clip.
#include <android/log.h>
#include <jni.h>

#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#include "whisper.h"

// Hundredths of a second, as whisper_vad_segments_get_segment_t0/t1 report them.
// 250/100 is 2.5, so an integer divide would not match.
static const float k_t0 = 250.f;
static const float k_t1 = 1100.f;
static const char * k_model_path = "silence-model.bin";

enum { k_fail = 0, k_zero = 1, k_one = 2 };
static int g_mode = k_fail;

struct FakeArray {
    jsize len;
    std::vector<float> data;
};

struct Seg {
    int n;
    float t0;
    float t1;
};

static char g_jstring_obj;
static FakeArray g_pcm;
static int g_vctx_dummy;
static Seg g_zero_seg = {0, 0.f, 0.f};
static Seg g_one_seg = {1, k_t0, k_t1};

static int g_init_calls = 0;
static int g_segments_calls = 0;
static int g_null_returns = 0;
static int g_samples_n = -1;
static int g_free_vctx = 0;
static int g_free_segs = 0;
static std::vector<std::string> g_logs;
static int g_failed = 0;

extern "C" int __android_log_print(int, const char *, const char * fmt, ...) {
    g_logs.emplace_back(fmt ? fmt : "");
    return 0;
}

extern "C" {

static const char * jni_GetStringUTFChars(JNIEnv *, jstring, jboolean *) {
    return k_model_path;
}
static void jni_ReleaseStringUTFChars(JNIEnv *, jstring, const char *) {}
static jsize jni_GetArrayLength(JNIEnv *, jarray array) {
    return reinterpret_cast<FakeArray *>(array)->len;
}
static void jni_GetFloatArrayRegion(JNIEnv *, jfloatArray array, jsize start, jsize len, jfloat * buf) {
    if (len <= 0) return;
    auto * a = reinterpret_cast<FakeArray *>(array);
    std::memcpy(buf, a->data.data() + start, sizeof(float) * static_cast<size_t>(len));
}
static jfloatArray jni_NewFloatArray(JNIEnv *, jsize len) {
    auto * a = new FakeArray;
    a->len = len;
    a->data.assign(static_cast<size_t>(len < 0 ? 0 : len), 0.f);
    return reinterpret_cast<jfloatArray>(a);
}
static void jni_SetFloatArrayRegion(JNIEnv *, jfloatArray array, jsize start, jsize len, const jfloat * buf) {
    if (len <= 0) return;
    auto * a = reinterpret_cast<FakeArray *>(array);
    std::memcpy(a->data.data() + start, buf, sizeof(float) * static_cast<size_t>(len));
}

// The glue calls these. Only the silence-finder ones do anything; the rest exist so the
// real file links. No ggml function is called (the glue only uses ggml types).
void whisper_log_set(ggml_log_callback, void *) {}
struct whisper_context_params whisper_context_default_params(void) { return {}; }
struct whisper_context * whisper_init_from_file_with_params(const char *, struct whisper_context_params) { return nullptr; }
void whisper_free(struct whisper_context *) {}

struct whisper_vad_context_params whisper_vad_default_context_params(void) { return {}; }
struct whisper_vad_params whisper_vad_default_params(void) { return {}; }

struct whisper_vad_context * whisper_vad_init_from_file_with_params(const char *, struct whisper_vad_context_params) {
    g_init_calls++;
    return reinterpret_cast<whisper_vad_context *>(&g_vctx_dummy);
}

struct whisper_vad_segments * whisper_vad_segments_from_samples(
        struct whisper_vad_context *, struct whisper_vad_params, const float *, int n_samples) {
    g_segments_calls++;
    g_samples_n = n_samples;
    if (g_mode == k_fail) {
        g_null_returns++;
        return nullptr;
    }
    if (g_mode == k_zero) return reinterpret_cast<whisper_vad_segments *>(&g_zero_seg);
    return reinterpret_cast<whisper_vad_segments *>(&g_one_seg);
}

int whisper_vad_segments_n_segments(struct whisper_vad_segments * segments) {
    return reinterpret_cast<Seg *>(segments)->n;
}
float whisper_vad_segments_get_segment_t0(struct whisper_vad_segments * segments, int) {
    return reinterpret_cast<Seg *>(segments)->t0;
}
float whisper_vad_segments_get_segment_t1(struct whisper_vad_segments * segments, int) {
    return reinterpret_cast<Seg *>(segments)->t1;
}
void whisper_vad_free_segments(struct whisper_vad_segments *) { g_free_segs++; }
void whisper_vad_free(struct whisper_vad_context * ctx) {
    if (ctx == reinterpret_cast<whisper_vad_context *>(&g_vctx_dummy)) g_free_vctx++;
}

struct whisper_full_params whisper_full_default_params(enum whisper_sampling_strategy) { return {}; }
int whisper_full(struct whisper_context *, struct whisper_full_params, const float *, int) { return 1; }
int whisper_full_n_segments(struct whisper_context *) { return 0; }
const char * whisper_full_get_segment_text(struct whisper_context *, int) { return ""; }
float whisper_full_get_segment_no_speech_prob(struct whisper_context *, int) { return 0.f; }
const char * whisper_print_system_info(void) { return ""; }

JNIEXPORT jfloatArray JNICALL
Java_dev_summitstudio_uponthyhead_WhisperNative_speech(JNIEnv * env, jclass, jstring jvad, jfloatArray jpcm, jint threads);

} // extern "C"

static JNINativeInterface_ g_fn;
static JNIEnv_ g_env;

static void sayf(bool ok, const char * fmt, ...) {
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    std::vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    std::printf("%s %s\n", ok ? "PASS" : "FAIL", buf);
    if (!ok) g_failed++;
}

static jfloatArray call_speech() {
    g_logs.clear();
    g_init_calls = 0;
    g_segments_calls = 0;
    g_null_returns = 0;
    g_samples_n = -1;
    g_free_vctx = 0;
    g_free_segs = 0;
    return Java_dev_summitstudio_uponthyhead_WhisperNative_speech(
        &g_env, nullptr, reinterpret_cast<jstring>(&g_jstring_obj),
        reinterpret_cast<jfloatArray>(&g_pcm), 2);
}

static void check_reached() {
    sayf(g_init_calls == 1 && g_segments_calls == 1 && g_samples_n == g_pcm.len,
         "finder ran on the real path (inits=%d, calls=%d, samples=%d)",
         g_init_calls, g_segments_calls, g_samples_n);
    sayf(g_free_vctx == 1, "vad context freed (frees=%d, want 1)", g_free_vctx);
}

static void check_array(const char * name, jfloatArray result, int want_len, float want0, float want1) {
    if (!result) {
        sayf(false, "%s: got null, expected an array of length %d", name, want_len);
        return;
    }
    auto * a = reinterpret_cast<FakeArray *>(result);
    if (a->len != want_len) {
        sayf(false, "%s: length %d, expected %d", name, a->len, want_len);
    } else if (want_len == 0) {
        sayf(true, "%s: empty array", name);
    } else if (a->data[0] == want0 && a->data[1] == want1) {
        sayf(true, "%s: [%.6g, %.6g]", name, a->data[0], a->data[1]);
    } else {
        sayf(false, "%s: got [%.6g, %.6g], expected [%.6g, %.6g] (t0/100, t1/100)",
             name, a->data[0], a->data[1], want0, want1);
    }
    delete a;
}

int main() {
    g_fn = JNINativeInterface_{};
    g_fn.GetStringUTFChars = jni_GetStringUTFChars;
    g_fn.ReleaseStringUTFChars = jni_ReleaseStringUTFChars;
    g_fn.GetArrayLength = jni_GetArrayLength;
    g_fn.GetFloatArrayRegion = jni_GetFloatArrayRegion;
    g_fn.NewFloatArray = jni_NewFloatArray;
    g_fn.SetFloatArrayRegion = jni_SetFloatArrayRegion;
    g_env.functions = &g_fn;

    g_pcm.len = 4;
    g_pcm.data = {0.25f, -0.5f, 0.125f, 1.f};
    const float want0 = k_t0 / 100.f;
    const float want1 = k_t1 / 100.f;
    if (want0 != 2.5f || want1 != 11.f) {
        std::printf("FAIL test bug: 250/100 and 1100/100 should be 2.5 and 11\n");
        return 1;
    }

    std::puts("== failure: whisper_vad_segments_from_samples returns null ==");
    g_mode = k_fail;
    jfloatArray failed = call_speech();
    check_reached();
    sayf(g_null_returns == 1, "silence finder returned null (null returns=%d)", g_null_returns);
    if (!failed) {
        sayf(true, "failure: returns null");
    } else {
        auto * a = reinterpret_cast<FakeArray *>(failed);
        if (a->len == 0) sayf(false, "failure: returned an empty array (length 0), not null");
        else sayf(false, "failure: returned an array of length %d, not null", a->len);
        delete a;
    }
    {
        const char * got = g_logs.empty() ? "" : g_logs[0].c_str();
        const bool logged = g_logs.size() == 1 && g_logs[0] == "the silence finder failed"
            && g_logs[0].find(k_model_path) == std::string::npos;
        sayf(logged, "failure: log is \"%s\" (want \"the silence finder failed\")", got);
    }
    sayf(g_free_segs == 0, "failure: null segments not freed (segment frees=%d)", g_free_segs);

    std::puts("== zero segments: a silent clip ==");
    g_mode = k_zero;
    check_array("zero", call_speech(), 0, 0.f, 0.f);
    sayf(g_null_returns == 0 && g_free_segs == 1 && g_free_vctx == 1,
         "zero: finder ran and both objects were freed (nulls=%d, segment frees=%d, context frees=%d)",
         g_null_returns, g_free_segs, g_free_vctx);

    std::puts("== one segment ==");
    g_mode = k_one;
    check_array("one", call_speech(), 2, want0, want1);
    sayf(g_null_returns == 0 && g_free_segs == 1 && g_free_vctx == 1,
         "one: finder ran and both objects were freed (nulls=%d, segment frees=%d, context frees=%d)",
         g_null_returns, g_free_segs, g_free_vctx);

    if (g_failed) {
        std::printf("%d failed\n", g_failed);
        return 1;
    }
    std::puts("ok");
    return 0;
}
