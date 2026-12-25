# Tiny LD_PRELOAD shim for droidloom-devices:
# PipeWire's impl-node.c omits "api.libcamera.location" from global_keys[], so
# pw_registry global events never carry front/back camera facing to
# droidloom-devices, causing Android to see both cameras as EXTERNAL (mapped to
# Camera1 FRONT -> mirrored preview on rear camera).
#
# This shim wraps pw_proxy_add_object_listener() on PipeWire Registry proxies
# and populates "api.libcamera.location" from the DeviceTree sensor orientation
# (/sys/firmware/devicetree/base/.../orientation) when missing. If upstream
# PipeWire or Droidloom populates it natively, this shim becomes a no-op.
{
  lib,
  stdenv,
  pkg-config,
  pipewire,
  writeText,
}:

let
  srcFile = writeText "droidloom-pw-location-shim.c" ''
    #define _GNU_SOURCE
    #include <dlfcn.h>
    #include <pthread.h>
    #include <stdint.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <string.h>
    #include <strings.h>

    #include <pipewire/pipewire.h>
    #include <spa/utils/dict.h>

    typedef void (*add_obj_listener_fn)(struct pw_proxy *, struct spa_hook *, const void *, void *);
    typedef const char *(*get_type_fn)(struct pw_proxy *, uint32_t *);

    static add_obj_listener_fn real_add = NULL;
    static get_type_fn real_get_type = NULL;
    static pthread_once_t init_once = PTHREAD_ONCE_INIT;

    static void init_syms(void) {
        real_add = (add_obj_listener_fn)dlsym(RTLD_NEXT, "pw_proxy_add_object_listener");
        real_get_type = (get_type_fn)dlsym(RTLD_NEXT, "pw_proxy_get_type");
    }

    struct reg_wrap {
        struct pw_registry_events orig;
        void *orig_data;
        void (*orig_removed)(struct spa_hook *);
    };

    static const char *infer_location_from_dt(const char *object_path) {
        static const char prefix[] = "libcamera:/base/";
        if (object_path == NULL || strncmp(object_path, prefix, sizeof(prefix) - 1) != 0)
            return NULL;
        const char *rel = object_path + sizeof(prefix) - 1;
        if (strstr(rel, "..") != NULL)
            return NULL;

        char path[512];
        int n = snprintf(path, sizeof(path), "/sys/firmware/devicetree/base/%s/orientation", rel);
        if (n <= 0 || (size_t)n >= sizeof(path))
            return NULL;

        FILE *f = fopen(path, "rb");
        if (f == NULL)
            return NULL;
        unsigned char buf[4];
        size_t got = fread(buf, 1, sizeof(buf), f);
        fclose(f);
        if (got != 4)
            return NULL;

        uint32_t val = ((uint32_t)buf[0] << 24) |
                       ((uint32_t)buf[1] << 16) |
                       ((uint32_t)buf[2] << 8)  |
                       ((uint32_t)buf[3]);
        switch (val) {
        case 0: return "front";
        case 1: return "back";
        case 2: return "external";
        default: return NULL;
        }
    }

    static const char *infer_location(const struct spa_dict *props) {
        const char *loc = infer_location_from_dt(spa_dict_lookup(props, PW_KEY_OBJECT_PATH));
        if (loc != NULL)
            return loc;

        const char *desc = spa_dict_lookup(props, PW_KEY_NODE_DESCRIPTION);
        if (desc != NULL) {
            if (strcasestr(desc, "back") != NULL ||
                strcasestr(desc, "rear") != NULL ||
                strstr(desc, "\xe5\x90\x8e") != NULL)
                return "back";
            if (strcasestr(desc, "front") != NULL ||
                strstr(desc, "\xe5\x89\x8d") != NULL)
                return "front";
        }
        return NULL;
    }

    static void wrapped_global(void *data, uint32_t id, uint32_t permissions,
                               const char *type, uint32_t version,
                               const struct spa_dict *props) {
        struct reg_wrap *w = data;
        if (w->orig.global == NULL)
            return;

        if (type != NULL && strcmp(type, PW_TYPE_INTERFACE_Node) == 0 && props != NULL) {
            const char *mclass = spa_dict_lookup(props, PW_KEY_MEDIA_CLASS);
            if (mclass != NULL && strcmp(mclass, "Video/Source") == 0 &&
                spa_dict_lookup(props, "api.libcamera.location") == NULL) {
                const char *loc = infer_location(props);
                if (loc != NULL) {
                    uint32_t n = props->n_items;
                    struct spa_dict_item *items = malloc((size_t)(n + 1) * sizeof(*items));
                    if (items != NULL) {
                        if (n > 0 && props->items != NULL)
                            memcpy(items, props->items, (size_t)n * sizeof(*items));
                        items[n] = SPA_DICT_ITEM_INIT("api.libcamera.location", loc);
                        struct spa_dict augmented = {
                            .flags = props->flags,
                            .n_items = n + 1,
                            .items = items,
                        };
                        w->orig.global(w->orig_data, id, permissions, type, version, &augmented);
                        free(items);
                        return;
                    }
                }
            }
        }

        w->orig.global(w->orig_data, id, permissions, type, version, props);
    }

    static void wrapped_global_remove(void *data, uint32_t id) {
        struct reg_wrap *w = data;
        if (w->orig.global_remove != NULL)
            w->orig.global_remove(w->orig_data, id);
    }

    static const struct pw_registry_events wrapped_registry_events = {
        PW_VERSION_REGISTRY_EVENTS,
        .global = wrapped_global,
        .global_remove = wrapped_global_remove,
    };

    static void wrap_removed(struct spa_hook *hook) {
        struct reg_wrap *w = hook->cb.data;
        void (*orig_removed)(struct spa_hook *) = w ? w->orig_removed : NULL;
        if (orig_removed != NULL)
            orig_removed(hook);
        free(w);
    }

    void pw_proxy_add_object_listener(struct pw_proxy *proxy,
                                      struct spa_hook *listener,
                                      const void *funcs,
                                      void *data) {
        pthread_once(&init_once, init_syms);
        if (real_add == NULL)
            return;

        if (proxy != NULL && listener != NULL && funcs != NULL && real_get_type != NULL) {
            const char *ptype = real_get_type(proxy, NULL);
            if (ptype != NULL && strcmp(ptype, PW_TYPE_INTERFACE_Registry) == 0) {
                struct reg_wrap *w = calloc(1, sizeof(*w));
                if (w != NULL) {
                    w->orig = *(const struct pw_registry_events *)funcs;
                    w->orig_data = data;
                    real_add(proxy, listener, &wrapped_registry_events, w);
                    w->orig_removed = listener->removed;
                    listener->removed = wrap_removed;
                    return;
                }
            }
        }

        real_add(proxy, listener, funcs, data);
    }
  '';
in
stdenv.mkDerivation {
  pname = "droidloom-pw-location-shim";
  version = "1.0";

  dontUnpack = true;

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ pipewire ];

  buildPhase = ''
    runHook preBuild
    $CC -shared -fPIC -O2 -Wall -Wextra \
      $(pkg-config --cflags libpipewire-0.3) \
      "${srcFile}" -o libdroidloom-pw-location-shim.so -ldl -lpthread
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm0755 libdroidloom-pw-location-shim.so \
      "$out/lib/libdroidloom-pw-location-shim.so"
    runHook postInstall
  '';

  meta = {
    description = "PipeWire Registry location property shim for droidloom-devices";
    license = lib.licenses.mit;
    platforms = [ "aarch64-linux" ];
  };
}
