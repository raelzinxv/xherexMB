#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <dispatch/dispatch.h>
#import <os/log.h>
#import "FloatingButton.h"

OS_LOG_DECLARE_DEFAULT(MamoballDylibLog);

#define LOG(fmt, ...) os_log(OS_LOG_DEFAULT, "[MamoballDylib] " fmt, ##__VA_ARGS__)

// IL2CPP runtime exports
typedef void* (*il2cpp_class_from_name_t)(void* image, const char* namespaze, const char* name);
typedef void* (*il2cpp_class_get_method_from_name_t)(void* klass, const char* name, int argsCount);
typedef void* (*il2cpp_class_get_field_from_name_t)(void* klass, const char* name);
typedef void (*il2cpp_field_static_get_value_t)(void* field, void* output);
typedef void (*il2cpp_field_static_set_value_t)(void* field, void* value);
typedef void (*il2cpp_field_get_value_t)(void* obj, void* field, void* output);
typedef void (*il2cpp_field_set_value_t)(void* obj, void* field, void* value);
typedef void* (*il2cpp_domain_get_t)(void);
typedef void* (*il2cpp_domain_get_assemblies_t)(void* domain, size_t* size);
typedef void* (*il2cpp_assembly_get_image_t)(void* assembly);
typedef void* (*il2cpp_runtime_invoke_t)(void* method, void* obj, void** params, void** exc);
typedef void* (*il2cpp_object_new_t)(void* klass);

static void* g_PlayerControllerClass = NULL;
static void* g_GamePadLayoutClass = NULL;
static void* g_KickMethod = NULL;
static void* g_IsMeMethod = NULL;
static void* g_OnSimulateTickMethod = NULL;
static void* g_GetKickStateMethod = NULL;
static void* g_GamePadLayoutInstanceField = NULL;
static void* g_PlayerControllerAllField = NULL;
static void* g_CurrentKickStateField = NULL;
static il2cpp_runtime_invoke_t g_il2cpp_runtime_invoke = NULL;
static il2cpp_field_static_get_value_t g_il2cpp_field_static_get = NULL;
static il2cpp_field_static_set_value_t g_il2cpp_field_static_set = NULL;
static il2cpp_field_get_value_t g_il2cpp_field_get = NULL;
static il2cpp_field_set_value_t g_il2cpp_field_set = NULL;
static uintptr_t g_UnityFrameworkBase = 0;
static dispatch_once_t g_ResolveOnce = 0;

static void ResolveIL2CPPExportsCallback(void* context);

// ============================================================
// Resolve IL2CPP metadata
// ============================================================
static void ResolveIL2CPPExports() {
    if (g_UnityFrameworkBase) return;
    
    void* handle = dlopen("UnityFramework", RTLD_LAZY | RTLD_NOLOAD);
    if (!handle) {
        const char* paths[] = { "@executable_path/Frameworks/UnityFramework.framework/UnityFramework" };
        for (size_t i = 0; i < sizeof(paths)/sizeof(paths[0]); i++) {
            handle = dlopen(paths[i], RTLD_LAZY);
            if (handle) break;
        }
    }
    if (!handle) {
        uint32_t n = _dyld_image_count();
        for (uint32_t i = 0; i < n; i++) {
            const char* name = _dyld_get_image_name(i);
            if (name && strstr(name, "UnityFramework")) {
                handle = dlopen(name, RTLD_LAZY | RTLD_NOLOAD);
                if (handle) break;
            }
        }
    }
    if (!handle) { LOG("ERRO: UnityFramework não encontrado"); return; }
    g_UnityFrameworkBase = (uintptr_t)handle;
    LOG("UnityFramework base: 0x%lx", g_UnityFrameworkBase);
    
    void* il2cpp_handle = dlopen("libil2cpp", RTLD_LAZY | RTLD_NOLOAD);
    if (!il2cpp_handle) il2cpp_handle = handle;
    if (!il2cpp_handle) { LOG("ERRO: libil2cpp não encontrado"); return; }
    
    il2cpp_class_from_name_t class_from_name = (il2cpp_class_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_from_name");
    il2cpp_class_get_method_from_name_t class_get_method = (il2cpp_class_get_method_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_method_from_name");
    il2cpp_class_get_field_from_name_t class_get_field = (il2cpp_class_get_field_from_name_t)dlsym(il2cpp_handle, "il2cpp_class_get_field_from_name");
    g_il2cpp_field_static_get = (il2cpp_field_static_get_value_t)dlsym(il2cpp_handle, "il2cpp_field_static_get_value");
    g_il2cpp_field_static_set = (il2cpp_field_static_set_value_t)dlsym(il2cpp_handle, "il2cpp_field_static_set_value");
    g_il2cpp_field_get = (il2cpp_field_get_value_t)dlsym(il2cpp_handle, "il2cpp_field_get_value");
    g_il2cpp_field_set = (il2cpp_field_set_value_t)dlsym(il2cpp_handle, "il2cpp_field_set_value");
    il2cpp_domain_get_t domain_get = (il2cpp_domain_get_t)dlsym(il2cpp_handle, "il2cpp_domain_get");
    il2cpp_domain_get_assemblies_t domain_get_assemblies = (il2cpp_domain_get_assemblies_t)dlsym(il2cpp_handle, "il2cpp_domain_get_assemblies");
    il2cpp_assembly_get_image_t assembly_get_image = (il2cpp_assembly_get_image_t)dlsym(il2cpp_handle, "il2cpp_assembly_get_image");
    g_il2cpp_runtime_invoke = (il2cpp_runtime_invoke_t)dlsym(il2cpp_handle, "il2cpp_runtime_invoke");
    
    if (!class_from_name || !class_get_method || !class_get_field || !g_il2cpp_field_static_get || !g_il2cpp_field_static_set || !g_il2cpp_field_get || !g_il2cpp_field_set || !domain_get || !domain_get_assemblies || !assembly_get_image || !g_il2cpp_runtime_invoke) {
        LOG("ERRO: exports IL2CPP faltando"); return;
    }
    
    void* domain = domain_get();
    size_t asm_count = 0;
    void* assemblies_ptr = domain_get_assemblies(domain, &asm_count);
    void** assemblies = (void**)assemblies_ptr;
    LOG("Encontrados %zu assemblies", asm_count);
    
    for (size_t i = 0; i < asm_count; i++) {
        void* image = assembly_get_image(assemblies[i]);
        if (!image) continue;
        
        if (!g_PlayerControllerClass) {
            g_PlayerControllerClass = class_from_name(image, "", "PlayerController");
            if (g_PlayerControllerClass) {
                LOG("Achou PlayerController no assembly %zu", i);
                g_KickMethod = class_get_method(g_PlayerControllerClass, "Kick", 0);
                g_IsMeMethod = class_get_method(g_PlayerControllerClass, "IsMe", 0);
                g_OnSimulateTickMethod = class_get_method(g_PlayerControllerClass, "OnSimulateTick", 0);
                g_PlayerControllerAllField = class_get_field(g_PlayerControllerClass, "ALL");
                if (g_KickMethod) LOG("Kick: %p", g_KickMethod);
                if (g_IsMeMethod) LOG("IsMe: %p", g_IsMeMethod);
                if (g_OnSimulateTickMethod) LOG("OnSimulateTick: %p", g_OnSimulateTickMethod);
                if (g_PlayerControllerAllField) LOG("ALL field: %p", g_PlayerControllerAllField);
            }
        }
        if (!g_GamePadLayoutClass) {
            g_GamePadLayoutClass = class_from_name(image, "", "GamePadLayout");
            if (g_GamePadLayoutClass) {
                LOG("Achou GamePadLayout no assembly %zu", i);
                g_GetKickStateMethod = class_get_method(g_GamePadLayoutClass, "GetKickState", 0);
                g_GamePadLayoutInstanceField = class_get_field(g_GamePadLayoutClass, "instance");
                g_CurrentKickStateField = class_get_field(g_GamePadLayoutClass, "mCurrentKickState");
                if (g_GetKickStateMethod) LOG("GetKickState: %p", g_GetKickStateMethod);
                if (g_GamePadLayoutInstanceField) LOG("instance field: %p", g_GamePadLayoutInstanceField);
                if (g_CurrentKickStateField) LOG("mCurrentKickState field: %p", g_CurrentKickStateField);
            }
        }
        if (g_PlayerControllerClass && g_GamePadLayoutClass) break;
    }
}

static void ResolveIL2CPPExportsCallback(void* context) { (void)context; ResolveIL2CPPExports(); }

// ============================================================
// Chama método instance
// ============================================================
static void InvokeInstanceMethod(void* obj, void* method, const char* name) {
    if (!g_il2cpp_runtime_invoke || !obj || !method) return;
    void* exc = NULL; void* params[1] = { NULL };
    LOG("Invocando %s no obj=%p...", name, obj);
    void* result = g_il2cpp_runtime_invoke(method, obj, params, &exc);
    if (exc) LOG("%s: EXCEÇÃO %p", name, exc); else LOG("%s: OK", name);
}

// ============================================================
// Pega local player iterando PlayerController.ALL
// ============================================================
static void* GetLocalPlayerController() {
    if (!g_PlayerControllerClass || !g_PlayerControllerAllField || !g_IsMeMethod || !g_il2cpp_runtime_invoke || !g_il2cpp_field_static_get) return NULL;
    
    void* all_list = NULL;
    g_il2cpp_field_static_get(g_PlayerControllerAllField, &all_list);
    if (!all_list) { LOG("ALL é NULL"); return NULL; }
    LOG("ALL list: %p", all_list);
    
    // Il2CppList: primeiro campo = size, segundo = items array
    // Tentamos ler o array de items
    // Como não temos API de List, tentamos chamar GetEnumerator ou acessar field
    // Abordagem simples: tenta achar via GameActivity ou outro singleton
    
    return NULL; // fallback abaixo
}

// ============================================================
// Executa macro: seta kick state + chama Kick() no local player
// ============================================================
static void ExecuteKickMacro() {
    dispatch_once_f(&g_ResolveOnce, NULL, ResolveIL2CPPExportsCallback);
    
    // 1. Seta mCurrentKickState no GamePadLayout
    if (g_GamePadLayoutInstanceField && g_CurrentKickStateField && g_il2cpp_field_static_get && g_il2cpp_field_set) {
        void* gamepad = NULL;
        g_il2cpp_field_static_get(g_GamePadLayoutInstanceField, &gamepad);
        if (gamepad) {
            LOG("GamePadLayout.instance: %p", gamepad);
            
            // KICK = 2
            int32_t v = 2;
            g_il2cpp_field_set(gamepad, g_CurrentKickStateField, &v);
            // Read-back
            int32_t rb = 0;
            g_il2cpp_field_get(gamepad, g_CurrentKickStateField, &rb);
            LOG("Setei mCurrentKickState=KICK(2), readback=%d", rb);
            
            usleep(16000);
            
            // POWER_KICK = 3
            v = 3;
            g_il2cpp_field_set(gamepad, g_CurrentKickStateField, &v);
            g_il2cpp_field_get(gamepad, g_CurrentKickStateField, &rb);
            LOG("Setei mCurrentKickState=POWER_KICK(3), readback=%d", rb);
        }
    }
    
    // 2. Tenta chamar Kick() direto no local player
    // Busca via GamePadLayout -> mMyPlayerController (field 0xB8 em GameActivity)
    // Ou itera PlayerController.ALL chamando IsMe()
    if (g_PlayerControllerAllField && g_il2cpp_field_static_get) {
        void* all_list = NULL;
        g_il2cpp_field_static_get(g_PlayerControllerAllField, &all_list);
        if (all_list) {
            // Tenta achar method GetEnumerator ou acessar items array
            // Como workaround, vamos tentar achar o player via MatchManager ou similar
        }
    }
    
    // 3. Fallback: acha PlayerController via Scene ou outra referência
    // Por enquanto, log
    LOG("Macro executado completo - se não chutou, precisa hook no input real");
}

// ============================================================
// Botão flutuante
// ============================================================
static void SetupFloatingButton() {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow* keyWindow = [UIApplication sharedApplication].keyWindow;
        if (!keyWindow) {
            for (UIWindow* window in [UIApplication sharedApplication].windows) {
                if (window.windowLevel == UIWindowLevelNormal && !window.hidden && window.frame.size.width > 0) {
                    keyWindow = window; break;
                }
            }
        }
        if (keyWindow) {
            [[FloatingButton sharedInstance] showInWindow:keyWindow];
            [[FloatingButton sharedInstance] setActionBlock:^{ ExecuteKickMacro(); }];
            LOG("Botão flutuante criado");
        } else {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SetupFloatingButton(); });
        }
    });
}

__attribute__((constructor))
static void MamoballDylib_Init() {
    LOG("Dylib carregada, agendando setup...");
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SetupFloatingButton(); });
    });
}

__attribute__((destructor))
static void MamoballDylib_Cleanup() {
    dispatch_async(dispatch_get_main_queue(), ^{ [[FloatingButton sharedInstance] remove]; });
    LOG("Dylib descarregada");
}
