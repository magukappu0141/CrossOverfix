/* 公式 gst-libav が pbutils から使う唯一の関数の受け皿。
 * CrossOver の pbutils が読み込まれていれば本物に渡し、無ければ何もしない
 * （AACの書き出しでしか使われないので、動画の再生には影響しない）。 */
#include <dlfcn.h>
typedef int gboolean;
typedef unsigned char guint8;
typedef unsigned int guint;

__attribute__((visibility("default")))
gboolean gst_codec_utils_aac_caps_set_level_and_profile(void *caps, const guint8 *cfg, guint len)
{
    static gboolean (*real)(void *, const guint8 *, guint);
    if (!real)
    {
        void *h = dlopen("/opt/cxoffice/lib64/libgstpbutils-1.0.0.dylib", RTLD_NOLOAD | RTLD_LAZY);
        if (h) real = (gboolean (*)(void *, const guint8 *, guint))dlsym(h, "gst_codec_utils_aac_caps_set_level_and_profile");
        if (real == gst_codec_utils_aac_caps_set_level_and_profile) real = 0;
    }
    return real ? real(caps, cfg, len) : 0;
}
